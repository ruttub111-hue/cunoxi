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

# Device portraits must be bundled, not requested from the network at runtime.
import json
import struct
portraits = root / 'TendiesMaker/Resources/Devices'
entries = json.loads((portraits / 'catalog.json').read_text(encoding='utf-8'))
required = {'iPhone XS', 'iPhone 11 Pro', 'iPhone 12 Pro', 'iPhone 13 Pro', 'iPhone 14 Pro', 'iPhone 15 Pro', 'iPhone 16 Pro', 'iPhone 17 Pro'}
assert required <= {entry['model'] for entry in entries}, 'Missing a supplied reference model'
assert len({entry['model'] for entry in entries}) == len(entries), 'Duplicate model'
for entry in entries:
    name = entry['file']
    assert Path(name).name == name and '..' not in name, name
    data = (portraits / name).read_bytes()
    assert data.startswith(b'\x89PNG\r\n\x1a\n'), name
    dimensions = struct.unpack('>II', data[16:24])
    assert dimensions == (entry['width'], entry['height']), (name, dimensions)
    assert hashlib.sha256(data).hexdigest() == entry['sha256'], name
    assert entry.get('backgroundRemoved'), 'Cutout missing: ' + name
    assert data[25] in (4, 6), 'PNG alpha channel missing: ' + name
if project.exists():
    assert 'Devices' in project.read_text(encoding='utf-8'), 'Regenerate Xcode project: Devices folder missing'
print(f'Device portrait resources verified: {len(entries)} real images')

# Native home artwork must be included by the asset catalog.
assets = root / 'TendiesMaker/Assets.xcassets'
for folder, filename in [('AppIcon.appiconset', 'AppIcon.png'), ('ForgeBlue.imageset', 'ForgeBlue.png')]:
    image = assets / folder / filename
    specification = json.loads((assets / folder / 'Contents.json').read_text(encoding='utf-8'))
    assert any(item.get('filename') == filename for item in specification['images']), filename
    data = image.read_bytes()
    assert data.startswith(b'\x89PNG\r\n\x1a\n'), filename
    width, height = struct.unpack('>II', data[16:24])
    assert min(width, height) >= 900, (filename, width, height)
    if folder == 'AppIcon.appiconset':
        assert (width, height) == (1024, 1024) and data[25] == 2, 'App icon must be opaque RGB 1024 square'
if project.exists():
    assert 'Assets.xcassets' in project.read_text(encoding='utf-8'), 'Asset catalog missing from generated project'
print('AppIcon and ForgeBlue asset catalog entries verified')
