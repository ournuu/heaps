#!/usr/bin/env python3
"""Fail if a target/OS/backend selector or direct native reference leaks into runtime core."""
from pathlib import Path
import re

root = Path(__file__).resolve().parent.parent
# These are adapter/driver implementations, or offline compiler/cache tools.
allowed = {
    'h3d/impl/' + name + '.hx' for name in (
        'DriverTypes', 'WebGPUDriver', 'DX12Driver', 'DirectXDriver', 'GlDriver', 'VulkanDriver',
        'NullDriver', 'PipelineCache', 'ShaderCache', 'LinearAllocator', 'Upscaling', 'Benchmark'
    )
} | {'hxsl/' + name + '.hx' for name in ('CacheFile', 'CacheFile2', 'CacheFileBuilder')}
files = [p for folder in ('h2d', 'h3d', 'hxsl') for p in (root / folder).rglob('*.hx')]
files += [root / p for p in (
    'hxd/App.hx', 'hxd/SceneEvents.hx', 'hxd/Timer.hx', 'hxd/Rand.hx', 'hxd/Pixels.hx', 'hxd/Save.hx',
    'hxd/res/Image.hx', 'hxd/res/Sound.hx', 'hxd/res/Font.hx', 'hxd/res/FontBuilder.hx',
    'hxd/snd/Driver.hx', 'hxd/snd/Manager.hx', 'hxd/fmt/hdr/Reader.hx', 'hxd/fmt/hmd/Library.hx'
)]
selector = re.compile(r'#(?:if|elseif)\b.*\b(?:hl|hl_ver|js|flash|cpp|cs|java|jvm|neko|sys|sdl|hlsdl|hldx|hlvk|usesys|usegl|dx12|nodejs|eval|html5)\b')
native = re.compile(r'\b(?:hl|js|sdl|dx|vk|openal)\.')
violations = []
count = 0
for file in files:
    name = file.relative_to(root).as_posix()
    if name in allowed:
        continue
    count += 1
    for line_no, line in enumerate(file.read_text().splitlines(), 1):
        if selector.search(line) or native.search(line):
            violations.append(f'{name}:{line_no}: {line.strip()}')
if violations:
    print('\n'.join(violations))
    raise SystemExit(1)
print(f'Platform boundary passed: {count} runtime files; no direct target selectors/native package references.')
