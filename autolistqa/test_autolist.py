"""Run offline checks against source or an install ZIP with Lupa's Lua 5.1."""
from pathlib import Path
import sys
from zipfile import ZipFile
from lupa.lua51 import LuaRuntime

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
NAME = "DakAutoList"


def test_addon(zipped=None):
    if zipped:
        with ZipFile(zipped) as z:
            assert all(p.startswith(NAME + "/") for p in z.namelist())
            source = {p.split("/", 1)[1]: z.read(p) for p in z.namelist()}
    else:
        source = {p.name: p.read_bytes() for p in (ROOT / NAME).iterdir()}
    toc = source[NAME + ".toc"].decode()
    assert "## Dependencies: Auctionator" in toc and "## Interface: 16001" in toc
    modules = [line.strip() for line in toc.splitlines() if line.endswith(".lua")]
    assert modules == ["Pricing.lua", "Disenchant.lua", "Inventory.lua", "Queue.lua", "UI.lua"]
    assert set(source) == {*modules, NAME + ".toc", "LICENSE", "README.md"}
    for suite in ("pricing", "queue", "ui"):
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.execute("C_AuctionHouse = {}")
        addon = lua.table()
        if suite == "ui":
            lua.execute((HERE / "mock.lua").read_text(encoding="utf-8"))
        for module in modules:
            if module == "UI.lua" and suite != "ui":
                continue
            lua.execute(source[module].decode("utf-8"), NAME, addon, name="@" + module)
        lua.execute((HERE / (suite + ".lua")).read_text(encoding="utf-8"), addon, name="@" + suite)


if __name__ == "__main__":
    test_addon(sys.argv[1] if len(sys.argv) > 1 else None)
