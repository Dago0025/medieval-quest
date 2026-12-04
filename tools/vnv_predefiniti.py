"""Riscrive i valori predefiniti di src/sim/vnv_rules.gd da data/regole/vizi_virtu.cfg (ADR-004: il file e i valori
predefiniti devono coincidere, lo controlla test_sim_vnv). Va rilanciato a ogni modifica di vizi_virtu.cfg.

uso: python tools/vnv_predefiniti.py [radice del progetto]
"""
import ast
import configparser
import os
import sys

EFFECT_KEYS = [("command", "comando"), ("dread", "terrore"), ("piety", "pieta"), ("acumen", "acume"), ("loyalty", "lealta"),
               ("influence", "influenza"), ("agricoltura", "agricoltura"), ("commercio", "commercio"), ("felicita", "felicita")]
INIZIO = "## --- valori predefiniti (tools/vnv_predefiniti.py) ---"
FINE = "## --- fine dei valori predefiniti ---"


def val(raw):
    raw = raw.strip()
    if raw in ("true", "false"):
        return raw == "true"
    return ast.literal_eval(raw)


def gd(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, str):
        return '"%s"' % v.replace('"', '\\"')
    if isinstance(v, list):
        return "[" + ", ".join(gd(x) for x in v) + "]"
    return str(v)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..")
    cfg = configparser.ConfigParser(interpolation=None, comment_prefixes=(";",), inline_comment_prefixes=None)
    cfg.optionxform = str
    cfg.read(os.path.join(root, "data", "regole", "vizi_virtu.cfg"), encoding="utf-8")
    order = val(cfg["gruppo"]["catene"])
    lines = [INIZIO, "var order := PackedStringArray(%s)" % gd(order),
             "## Catena -> Dictionary {\"nome\", \"contatore\", \"soglie\" (Array di int), \"scala\", \"solo_capo\",",
             "## \"effetti\": attributo o effetto sulla provincia -> Array di int (uno per livello)}.", "var chains := {"]
    for ch in order:
        s = cfg[ch]
        eff = []
        for attr, key in EFFECT_KEYS:
            if key in s:
                eff.append('"%s": %s' % (attr, gd(val(s[key]))))
        lines.append('\t"%s": {' % ch)
        lines.append('\t\t"nome": %s, "contatore": %s, "soglie": %s, "scala": %d, "solo_capo": %s,' % (
            gd(val(s["nome"])), gd(val(s["contatore"])), gd(val(s["soglie"])), max(1, val(s.get("scala", "1"))), gd(val(s.get("solo_capo", "false")))))
        lines.append('\t\t"effetti": {%s},' % ", ".join(eff))
        lines.append("\t},")
    lines.append("}")
    lines.append("## Parametri dei contatori annuali ([annuali], VnvYearly).")
    lines.append("var yearly := {")
    for k, v in cfg["annuali"].items():
        lines.append('\t"%s": %s,' % (k, gd(val(v))))
    lines.append("}")
    lines.append(FINE)
    path = os.path.join(root, "src", "sim", "vnv_rules.gd")
    text = open(path, encoding="utf-8").read()
    a, b = text.index(INIZIO), text.index(FINE) + len(FINE)
    open(path, "w", encoding="utf-8", newline="\n").write(text[:a] + "\n".join(lines) + text[b:])
    print(len(order), "catene,", len(cfg["annuali"]), "parametri annuali")


if __name__ == "__main__":
    main()
