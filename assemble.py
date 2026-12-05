from pathlib import Path
import hashlib,shutil
here=Path(__file__).resolve().parent
dest=here/'FuPai-legacy-authoring-changes.zip'
with dest.open('xb') as out:
 for f in sorted((here/'parts').iterdir()):
  with f.open('rb') as part:shutil.copyfileobj(part,out)
with dest.open('rb') as f:assert hashlib.file_digest(f,'sha256').hexdigest()=='6e27f0239491a4938a85d8e379cd790ba549b1b615e7ee47288fb389a89e0bf5'
print(dest)
