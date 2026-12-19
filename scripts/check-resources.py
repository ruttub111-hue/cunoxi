"""Fail early if the source JPEG is missing, renamed, truncated or replaced."""
from pathlib import Path
import hashlib

root = Path(__file__).resolve().parents[1]
resource = root / 'TendiesMaker/Resources/GhostReference.jpg'
if not resource.is_file():
    raise SystemExit('Missing TendiesMaker/Resources/GhostReference.jpg. Upload the Resources directory to GitHub.')
data = resource.read_bytes()
if not (data.startswith(b'\xff\xd8') and data.endswith(b'\xff\xd9')):
    raise SystemExit('GhostReference.jpg is not a complete JPEG file.')
digest = hashlib.sha256(data).hexdigest()
if digest != 'c59d13a46682109ba79c5972a3f2c67aa0c034957a9de453ba1e3c939815356f':
    raise SystemExit('GhostReference.jpg differs from the supplied reference image; restore it from the project archive.')
print(f'Ghost JPEG source present: {len(data)} bytes; SHA256 {digest}')
project = root / 'TendiesMaker.xcodeproj/project.pbxproj'
if project.exists() and 'GhostReference.jpg' not in project.read_text(encoding='utf-8'):
    raise SystemExit('Generated project has no GhostReference.jpg reference. Regenerate with the supplied project.yml.')
