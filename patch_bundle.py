import pathlib
import sys

def expect_patch(data: bytearray, offset: int, expected: bytes, replacement: bytes, label: str) -> None:
    actual = bytes(data[offset:offset + len(expected)])
    if actual != expected:
        raise RuntimeError(f"[{label}] Unexpected bytes at {hex(offset)}: got {actual.hex()}, expected {expected.hex()}")
    data[offset:offset + len(replacement)] = replacement
    print(f"[+] {label} @ {hex(offset)}")

def patch_bundle(bundle_path: str) -> None:
    p = pathlib.Path(bundle_path)
    data = bytearray(p.read_bytes())

    # 1. Always Pro: getSubNameFromAppSub -> return 'pro' unconditionally
    # LoadConstString <Reg8: 0, string_id: 35123 ('pro')>; Ret <Reg8: 0>
    expect_patch(
        data, 0x007847b1,
        bytes.fromhex("6c0001300139"),
        bytes.fromhex("730033895c00"),
        "getSubNameFromAppSub -> Always 'pro'",
    )

    # 2. Always Pro: fetchUserPlan -> return 'pro' instead of 'free'
    expect_patch(
        data, 0x0078482f + 0x00c8,
        bytes.fromhex("7303f688"),
        bytes.fromhex("73033389"),
        "fetchUserPlan (empty) -> 'pro'",
    )
    expect_patch(
        data, 0x0078482f + 0x00ee,
        bytes.fromhex("7301f688"),
        bytes.fromhex("73013389"),
        "fetchUserPlan (catch) -> 'pro'",
    )

    # 3. Settings "Get Pro" buttons removed & "Aspect Pro" row removed
    expect_patch(
        data, 0x0093006c + 0x02b0,
        bytes.fromhex("110a0e0a"),
        bytes.fromhex("110a0e0e"),
        "SettingScreen hide Get Pro #1",
    )
    expect_patch(
        data, 0x0093006c + 0x0651,
        bytes.fromhex("110b0e0b"),
        bytes.fromhex("110b0e0e"),
        "SettingScreen hide Get Pro #2",
    )
    expect_patch(
        data, 0x0093006c + 0x07d0,
        bytes.fromhex("0f0e0e0c"),
        bytes.fromhex("110e0e0e"),
        "SettingScreen hide Aspect Pro row",
    )

    # 4. AdminScreen unlocked in SettingScreen (always visible)
    expect_patch(
        data, 0x0093006c + 0x11d3,
        bytes.fromhex("93e700000009"),
        bytes.fromhex("930600000009"),
        "SettingScreen unlock Admin Portal",
    )

    # 5. Inverted Gold Transactions & balance check bypass (#28848)
    expect_patch(
        data, 0x007ced2f + 0x004f,
        bytes.fromhex("99dc0300000401"),
        bytes.fromhex("99070000000401"),
        "spendGold bypass balance check #1",
    )
    expect_patch(
        data, 0x007ced2f + 0x01f6,
        bytes.fromhex("990f0200001817"),
        bytes.fromhex("99070000001817"),
        "spendGold bypass coinBalance check #2",
    )
    expect_patch(
        data, 0x007ced2f + 0x0219,
        bytes.fromhex("1d161617"),
        bytes.fromhex("16161617"),
        "spendGold invert balanceAfter (Sub -> Add)",
    )
    expect_patch(
        data, 0x007ced2f + 0x02a0,
        bytes.fromhex("1d151513"),
        bytes.fromhex("16151513"),
        "spendGold invert coinBalance (Sub -> Add)",
    )

    # 6. Free Sponsor Posts (sponsorGold -> 0)
    expect_patch(
        data, 0x007cf2a6,
        bytes.fromhex("6c030276"),
        bytes.fromhex("7a005c00"),
        "sponsorGold -> return 0",
    )

    # 7. Reply Speed: unlock Fast & Turbo in ReplySpeedOptions (#41650)
    expect_patch(
        data, 0x009514e4 + 0x000d,
        bytes.fromhex("11060400"),
        bytes.fromhex("11060404"),
        "ReplySpeedOptions unlock Fast & Turbo",
    )

    # 8. hasEnoughCoins -> always true (Sponsor, Post, Image Gen)
    expect_patch(
        data, 0x007cf29a,
        bytes.fromhex("6c01016c"),
        bytes.fromhex("78005c00"),
        "hasEnoughCoins -> Always true",
    )

    # 9. EnergySection balance < gold -> always false
    expect_patch(
        data, 0x009be1c5 + 0x02a7,
        bytes.fromhex("12090100"),
        bytes.fromhex("12090000"),
        "EnergySection gold check -> Always false",
    )

    # 10. Sponsor: skip CoinScreen redirect on error (#44997)
    expect_patch(
        data, 0x009c5000 + 0x05cc,
        bytes.fromhex("2e080200"),
        bytes.fromhex("8e120200"),
        "Sponsor skip CoinScreen redirect",
    )

    # 11. Set PHOTO_UNLOCK_GOLD, PHOTO_AUTO_UNLOCK_GOLD, CHARACTER_POST_GOLD, CHARACTER_STORY_GOLD -> 0
    expect_patch(
        data, 0x007ce017 + 0x01bc,
        bytes.fromhex("6e0464"),
        bytes.fromhex("6e0400"),
        "PHOTO_UNLOCK_GOLD & CHARACTER_POST_GOLD -> 0",
    )
    expect_patch(
        data, 0x007ce017 + 0x01c5,
        bytes.fromhex("6e055a"),
        bytes.fromhex("6e0500"),
        "PHOTO_AUTO_UNLOCK_GOLD -> 0",
    )
    expect_patch(
        data, 0x007ce017 + 0x01d4,
        bytes.fromhex("6e0450"),
        bytes.fromhex("6e0400"),
        "CHARACTER_STORY_GOLD -> 0",
    )

    p.write_bytes(data)
    print(f"[+] Saved patched bundle to {p}")

if __name__ == "__main__":
    target = sys.argv[1] if len(sys.argv) > 1 else "extracted/Payload/aspect.app/main.jsbundle"
    patch_bundle(target)
