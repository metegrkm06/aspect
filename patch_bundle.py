import pathlib
import sys

def patch_bundle(bundle_path: str) -> None:
    p = pathlib.Path(bundle_path)
    data = bytearray(p.read_bytes())

    # 1. Pro Subscription: SettingScreen (0x0093006c + 0x07d0)
    # StrictEq (0x0f) -> StrictNeq (0x10) so non-pro falls through into pro branch
    pro_off = 0x0093006c + 0x07d0
    if data[pro_off] == 0x0f:
        data[pro_off] = 0x10
        print(f"[+] Patched SettingScreen pro check at {hex(pro_off)}: StrictEq -> StrictNeq")
    else:
        print(f"[!] Unexpected bytes at {hex(pro_off)}: {data[pro_off:pro_off+4].hex()}")
        sys.exit(1)

    p.write_bytes(data)
    print(f"[+] Saved patched bundle to {p}")

if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else "extracted/Payload/aspect.app/main.jsbundle"
    patch_bundle(target)
