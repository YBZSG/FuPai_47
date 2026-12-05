from pathlib import Path
import os,subprocess,hashlib,json
from zipfile import ZipFile
q=Path(__file__).parent/'pigment'
apk=q/'package'/'符拍.apk'
sdk=Path('F:/vs2026/Shared/Android/android-sdk/build-tools/36.0.0')
jdk=Path('F:/vs2026/Shared/Android/openjdk/jdk-21.0.8/bin')
store=Path('C:/Users/21293/.android/debug.keystore')
env={**os.environ,'FUPAI_LOCAL_SIGNING_PASS':'android'}
cert=subprocess.check_output([str(jdk/'keytool.exe'),'-exportcert','-keystore',str(store),'-storepass:env','FUPAI_LOCAL_SIGNING_PASS','-alias','androiddebugkey'],env=env)
expected='0089b4bac98b3498773758044ed55cbad382c8ac050e1bf8a478f3ab62a59b1f'
assert hashlib.sha256(cert).hexdigest()==expected, 'Existing APK has a different signing identity'
subprocess.run([str(sdk/'zipalign.exe'),'-c','-P','16','4',str(apk)],check=True)
unsigned=q/'android-aligned-unsigned.apk'
apk.replace(unsigned)
sign=[str(jdk/'java.exe'),'-jar',str(sdk/'lib/apksigner.jar')]
subprocess.run(sign+['sign','--ks',str(store),'--ks-key-alias','androiddebugkey','--ks-pass','env:FUPAI_LOCAL_SIGNING_PASS','--v4-signing-enabled','true','--out',str(apk),str(unsigned)],env=env,check=True)
certinfo=subprocess.check_output(sign+['verify','--verbose','--print-certs',str(apk)],text=True,encoding='utf8')
assert expected in certinfo and 'v2 scheme (APK Signature Scheme v2): true' in certinfo and 'v3 scheme (APK Signature Scheme v3): true' in certinfo
subprocess.run([str(sdk/'zipalign.exe'),'-c','-P','16','4',str(apk)],check=True)
with ZipFile(apk) as z:
    base=Path('H:/FuPai-CastFix-20261205/project')
    for text in ['stockade_guard_motion.png','stockade_guard_strokes.png']:
        resource=next(n for n in z.namelist() if text in n and n.endswith('.ctex'))
        assert z.read(resource)==(base/'.godot/imported'/Path(resource).name).read_bytes(),text
    hands=next(n for n in z.namelist() if n.endswith('/stroke_hands.json'))
    assert json.loads(z.read(hands))==json.loads((base/'assets/art/campaign/stroke_hands.json').read_bytes())
print('APK v2/v3 verified, original signing identity matched, 16 KiB alignment verified, both painted textures and grip positions matched')
