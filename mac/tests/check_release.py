"""Verify a Mistpaw universal macOS ZIP without depending on the host CPU."""
import hashlib
import math
import plistlib
import stat
import struct
import sys
import zipfile
from pathlib import PurePosixPath


def check(condition, message):
    if not condition:
        raise ValueError(message)


def verify_resource(data, record, name):
    # Apple emits either a digest directly or a dictionary with hash and/or hash2.
    if isinstance(record, bytes):
        check(len(record) in (20, 32), f"Unknown digest length for {name}")
        record = {"hash" if len(record) == 20 else "hash2": record}
    check(isinstance(record, dict) and ("hash" in record or "hash2" in record),
          f"Missing resource digest for {name}")
    for key, algorithm in (("hash", hashlib.sha1), ("hash2", hashlib.sha256)):
        if key in record:
            check(algorithm(data).digest() == record[key], f"Invalid {key} for {name}")


def verify_slice(image, cpu, info, seal):
    magic, actual_cpu, _, filetype, ncmd = struct.unpack_from("<5I", image)
    check((magic, actual_cpu, filetype) == (0xFEEDFACF, cpu, 2), "Invalid 64-bit executable")
    start = 32
    signature = None
    frameworks = []
    has_main = False
    min_os = None
    for i in range(ncmd):
        cmd, size = struct.unpack_from("<II", image, start)
        check(8 <= size <= len(image) - start, "Invalid load command")
        if cmd == 0x1D:
            pos, count = struct.unpack_from("<II", image, start + 8)
            check(pos + count <= len(image), "Signature outside its architecture slice")
            signature = image[pos:pos + count]
        elif cmd == 0x32:
            platform, min_os = struct.unpack_from("<II", image, start + 8)
            check(platform == 1, "Expected macOS platform")
        elif cmd == 0x24:
            min_os = struct.unpack_from("<I", image, start + 8)[0]
        elif cmd == 0x80000028:
            has_main = 0 < struct.unpack_from("<Q", image, start + 8)[0] < len(image)
        elif cmd in (0xC, 0x80000018, 0x8000001F):
            path_offset = struct.unpack_from("<I", image, start + 8)[0]
            frameworks.append(image[start + path_offset:start + size].split(b"\0", 1)[0].decode())
        start += size
    check(min_os == 11 << 16 and has_main and signature, "Missing macOS 11 entry point or signature")
    check(frameworks and all(f.startswith(("/usr/lib/", "/System/Library/Frameworks/")) for f in frameworks),
          "Non-system runtime dependency")
    magic, length, nblob = struct.unpack_from(">III", signature)
    check(magic == 0xFADE0CC0 and 12 + nblob * 8 <= length <= len(signature), "Invalid embedded signature")
    slots = {}
    for i in range(nblob):
        slot, offset = struct.unpack_from(">II", signature, 12 + i * 8)
        check(slot not in slots and 12 + nblob * 8 <= offset <= length - 8, "Invalid signature slot")
        size = struct.unpack_from(">I", signature, offset + 4)[0]
        check(8 <= size <= length - offset, "Signature blob overflow")
        slots[slot] = signature[offset:offset + size]
    cd = slots[0]
    cmagic, _, version, flags, hpos, namepos, special, pages, limit = struct.unpack_from(">9I", cd)
    width, kind, platform, pagebits = struct.unpack_from("4B", cd, 36)
    check(cmagic == 0xFADE0C02 and flags & 2 and width == 32 and kind == 2, "Expected SHA-256 ad hoc signature")
    check(cd[namepos:].split(b"\0", 1)[0] == b"studio.mistpaw.desktop", "Wrong signing identifier")
    if version >= 0x20300 and limit == 0:
        limit = struct.unpack_from(">Q", cd, 56)[0]
    block = (1 << pagebits) if pagebits else limit
    check(limit == pos and limit > 0 and pages == math.ceil(limit / block), "Signed code range mismatch")
    check(special >= 3 and hpos >= special * width and hpos + pages * width <= len(cd),
          "Invalid CodeDirectory hash table")
    for i in range(pages):
        digest = hashlib.sha256(image[i * block:min((i + 1) * block, limit)]).digest()
        check(digest == cd[hpos+i*width:hpos+(i+1)*width], "Executable page hash mismatch")
    # A requirements blob is optional in an ad-hoc signature. Its reserved hash
    # must be zero when absent. Embedded entitlements, if present, are verified too.
    for index in range(1, special + 1):
        content = {1: info, 3: seal}.get(index, slots.get(index))
        expected = hashlib.sha256(content).digest() if content is not None else bytes(width)
        begin = hpos - index * width
        check(expected == cd[begin:begin+width], f"Signed special slot {index} mismatch")
    print(f"PASS {cpu:#x}: macOS 11, system libraries, {pages} signed code pages and all bundle slots")


def verify(path):
    with zipfile.ZipFile(path) as bundle:
        check(bundle.testzip() is None, "Archive CRC mismatch")
        names = bundle.namelist()
        check(len(set(names)) == len(names) and all(not PurePosixPath(n).is_absolute()
              and ".." not in PurePosixPath(n).parts for n in names), "Invalid archive paths")
        binaries = [n for n in names if PurePosixPath(n).parts[-4:] == ("盖.app", "Contents", "MacOS", "Mistpaw")]
        check(len(binaries) == 1, "Expected exactly one 盖.app executable")
        executable = binaries[0]
        entry = bundle.getinfo(executable)
        mode = entry.external_attr >> 16
        check(entry.create_system == 3 and stat.S_ISREG(mode) and mode & 0o111 == 0o111,
              "Executable permissions lost in ZIP")
        contents = executable.rsplit("MacOS/", 1)[0]
        info = bundle.read(contents + "Info.plist")
        meta = plistlib.loads(info)
        check(meta["CFBundleName"] == meta["CFBundleDisplayName"] == "盖" and
              meta["CFBundleShortVersionString"] == "1.1.0" and meta["CFBundleIdentifier"] == "studio.mistpaw.desktop"
              and meta["CFBundleExecutable"] == "Mistpaw" and meta["LSUIElement"]
              and meta["LSMinimumSystemVersion"] == "11.0", "Incorrect Finder bundle metadata")
        seal = bundle.read(contents + "_CodeSignature/CodeResources")
        digests = plistlib.loads(seal)["files2"]
        resource_names = [n for n in names if n.startswith(contents+"Resources/") and not n.endswith("/")]
        check({key for key in digests if key.startswith("Resources/")} == {n[len(contents):] for n in resource_names},
              "ZIP resources differ from the signature manifest")
        check(contents + "Resources/assets/drive.png" in resource_names, "Missing driving sprite")
        for name in resource_names:
            relative = name[len(contents):]
            verify_resource(bundle.read(name), digests[relative], relative)
        manual = contents + "Resources/使用手册.html"
        loose = executable[:-len("盖.app/Contents/MacOS/Mistpaw")] + "使用手册.html"
        check(bundle.read(manual) == bundle.read(loose), "Manual differs from application copy")
        raw = bundle.read(executable)
        check(struct.unpack_from(">II", raw) == (0xCAFEBABE, 2), "Expected universal executable")
        cpus = set()
        for i in range(2):
            cpu, _, offset, length, align = struct.unpack_from(">5I", raw, 8 + i * 20)
            check(offset % (1 << align) == 0 and offset + length <= len(raw), "Invalid slice alignment")
            verify_slice(raw[offset:offset+length], cpu, info, seal)
            cpus.add(cpu)
        check(cpus == {0x01000007, 0x0100000C}, "Expected Intel x86_64 and Apple arm64")
        print(f"PASS {len(resource_names)} sealed resources, archive permissions and standalone guide")


if __name__ == "__main__":
    verify(sys.argv[1])
