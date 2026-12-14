"""Přidá nové téma tratí do rotace týdenních sezón (scripts/track/season.gd, registr THEMES).

Použití:  python tools/add_theme.py <id> "<Název>" [první_sezóna] [--dry]

Téma musí už mít vzhled ve WorldView3D.THEMES (klíč <id>). Bez `první_sezóna` se nastaví aktuální sezóna + 2,
tedy sezóna, kterou ještě nikdo neviděl, a hráči s novou verzí hry mají čas aktualizovat; minulé a běžící sezóny
se tím nemění. Pak spusť `godot --headless -s tools/season_test.gd` (témata v týdnu různá, poměr typů)."""
import datetime
import re
import sys
from pathlib import Path

EPOCH_DAY = 20801  # musí odpovídat Season.EPOCH_DAY

root = Path(__file__).resolve().parent.parent
args = [a for a in sys.argv[1:] if not a.startswith("--")]
dry = "--dry" in sys.argv
if len(args) < 2:
    sys.exit(__doc__)
tid, name = args[0], args[1]
if not re.fullmatch(r"[a-z_]+", tid):
    sys.exit("id musí být malými písmeny, např. lava")

wv = (root / "scripts/view3d/world_view_3d.gd").read_text(encoding="utf-8")
if f'"{tid}": {{\n' not in wv:
    sys.exit(f'WorldView3D.THEMES nemá téma "{tid}" – nejdřív přidej jeho vzhled a stavěč prostředí.')

season_path = root / "scripts/track/season.gd"
s = season_path.read_text(encoding="utf-8")
if f'"id": "{tid}"' in s:
    sys.exit("téma už v registru je")

try:
    from zoneinfo import ZoneInfo
    now = datetime.datetime.now(ZoneInfo("Europe/Prague"))
except Exception:
    now = datetime.datetime.utcnow() + datetime.timedelta(hours=1)
day = (now.date() - datetime.date(1970, 1, 1)).days
current = max((day - EPOCH_DAY) // 7 + 1, 1)
since = int(args[2]) if len(args) > 2 else current + 2

m = re.search(r"const THEMES := \[\n(.*?)\n\]", s, re.S)
line = f'\t{{"id": "{tid}", "name": "{name}", "since": {since}}},'
new = s[: m.end(1)] + "\n" + line + s[m.end(1):]
print(f"aktuální sezóna {current}, nové téma „{name}“ ({tid}) se začne losovat od sezóny {since}")
if not dry:
    season_path.write_text(new, encoding="utf-8", newline="")
    print("zapsáno do scripts/track/season.gd; spusť tools/season_test.gd")
