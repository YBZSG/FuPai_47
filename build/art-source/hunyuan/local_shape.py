"""Generate raw, untextured GLBs with Tencent Hunyuan3D-2mv on a local CUDA GPU."""
import argparse
import hashlib
import json
from pathlib import Path
import time

import numpy as np
from PIL import Image
import torch
import trimesh
from hy3dgen.shapegen import Hunyuan3DDiTFlowMatchingPipeline
from hy3dgen.shapegen.pipelines import export_to_trimesh


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--weights", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--view-root", type=Path, help="Directory containing the per-role transparent reference views")
    parser.add_argument("--fields", type=Path)
    parser.add_argument("--resolution", type=int, default=384)
    parser.add_argument("--seed", type=int, default=12345)
    parser.add_argument("roles", nargs="+", choices=("hero", "hermit", "rider", "guard"))
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    dest = args.output or root
    weight_file = args.weights / "model.fp16.safetensors"
    with weight_file.open("rb") as stream:
        checksum = hashlib.file_digest(stream, "sha256").hexdigest()
    variant, steps = {
        "172d7a989b99f66af760da0080d8c6f6350c72609536cf0c55b87a4afa574e45": ("hunyuan3d-dit-v2-mv-turbo", 5),
        "d36f5881bcdc56726b73e517cd444c13c60732431622da7268145355c8d38e9c": ("hunyuan3d-dit-v2-mv", 50),
    }[checksum]
    args.work.mkdir(parents=True, exist_ok=True)
    torch.set_num_threads(4)
    with torch.inference_mode():
        # Construct directly in fp16 to keep this within the laptop's host RAM.
        torch.set_default_dtype(torch.float16)
        pipe = Hunyuan3DDiTFlowMatchingPipeline.from_single_file(
            str(weight_file), str(args.weights / "config.yaml"),
            device="cpu", dtype=torch.float16, use_safetensors=True,
        )
        torch.set_default_dtype(torch.float32)
        pipe.device = torch.device("cuda")
        pipe.conditioner.to(pipe.device)
        pipe.model.to(pipe.device)
        pipe.model.eval()
        pipe.vae.eval()
        pipe.conditioner.eval()
        latents = {}
        views = {}
        for role in args.roles:
            inputs = {view: (args.view_root or root) / role / f"{view}.png" for view in ("front", "right", "back")}
            views[role] = {view: hashlib.sha256(path.read_bytes()).hexdigest() for view, path in inputs.items()}
            tag = hashlib.sha256("".join(views[role].values()).encode()).hexdigest()[:12]
            cache = args.work / f"{role}-{variant}-{tag}-{args.seed}.pt"
            if cache.is_file():
                latents[role] = torch.load(cache, weights_only=True, map_location="cpu")
                continue
            images = {view: Image.open(path).convert("RGBA") for view, path in inputs.items()}
            print(f"{role}: sampling from three RGBA views", flush=True)
            latents[role] = pipe(image=images, num_inference_steps=steps, guidance_scale=5,
                                 generator=torch.Generator("cpu").manual_seed(args.seed),
                                 output_type="latent").cpu()
            torch.save(latents[role], cache)
        pipe.model.cpu()
        pipe.conditioner.cpu()
        torch.cuda.empty_cache()
        pipe.vae.to(pipe.device)
        for role in args.roles:
            print(f"{role}: extracting mesh at {args.resolution}", flush=True)
            started = time.monotonic()
            features = pipe.vae(latents[role].cuda() / pipe.vae.scale_factor)
            grid = pipe.vae.volume_decoder(features, pipe.vae.geo_decoder, bounds=1.01, mc_level=0.0,
                                           num_chunks=6000, octree_resolution=args.resolution, enable_pbar=False)
            if args.fields:
                args.fields.mkdir(parents=True, exist_ok=True)
                np.save(args.fields / f"{role}.npy", grid[0].half().cpu().numpy())
            surfaces = pipe.vae.surface_extractor(grid, bounds=1.01, mc_level=0.0,
                                                  octree_resolution=args.resolution)
            mesh = export_to_trimesh(surfaces)[0]
            del grid, features, surfaces
            output = dest / role / "hunyuan-raw.glb"
            output.parent.mkdir(parents=True, exist_ok=True)
            temporary = output.with_suffix(".glb.partial")
            mesh.export(temporary, file_type="glb")
            check = trimesh.load(temporary, file_type="glb", force="mesh")
            if not len(check.faces) or not np.isfinite(check.vertices).all() or not (check.extents > 0).all():
                raise ValueError(f"{role}: invalid GLB geometry")
            temporary.replace(output)
            record = dict(role=role, model=f"tencent/Hunyuan3D-2mv/{variant}",
                          source="local CUDA", weights_sha256=checksum,
                          seed=args.seed, steps=steps, resolution=args.resolution, inputs=views[role],
                          vertices=len(check.vertices), faces=len(check.faces),
                          sha256=hashlib.sha256(output.read_bytes()).hexdigest(), glb_bytes=output.stat().st_size)
            (output.parent / "generation.json").write_text(json.dumps(record, indent=2), encoding="utf8")
            print(f"{role}: {len(check.faces):,} triangles, {time.monotonic()-started:.1f}s -> {output}", flush=True)
            torch.cuda.empty_cache()


if __name__ == "__main__":
    main()
