"""Measure the Portuguese text presented by the compact in-game notebook."""
import json
import math
import re
import unicodedata
from collections import Counter
from pathlib import Path
from statistics import median

GROUPS = ("Runas", "Relíquias", "Modificadores", "Peças")
FIELDS = ("header", "meta", "life", "label", "result")
TARGETS = {
    "Runas": {"median": 10, "p90": 16, "short_share": 0.60},
    "Relíquias": {"median": 12, "p90": 17},
}


def words(text):
    normalized = unicodedata.normalize("NFC", text).casefold()
    normalized = re.sub(r"\d+[ªº]", " ", normalized)
    return re.findall(r"[^\W\d_]+(?:[-’'][^\W\d_]+)*", normalized)


def distribution(lengths):
    ordered = sorted(lengths)
    if not ordered:
        raise ValueError("Categoria sem fichas no catálogo")
    short = sum(size <= 10 for size in ordered)
    return {
        "items": len(ordered), "words": sum(ordered), "median": median(ordered),
        "p90": ordered[math.ceil(len(ordered) * .9) - 1], "max": max(ordered),
        "at_most_10": short, "short_share": short / len(ordered),
        "bands": [sum(lo <= size <= hi for size in ordered)
                  for lo, hi in [(0, 5), (6, 10), (11, 15), (16, 20), (21, math.inf)]],
    }


def measure(rows):
    items, groups = {}, {}
    for row in rows:
        key = "/".join(row[f] for f in ("modo", "grupo", "id"))
        tokens = words(row["label"])
        if key in items or not row["header"].strip() or not row["label"].strip():
            raise ValueError(f"Ficha inválida ou repetida: {key}")
        items[key] = {
            "name": row["header"], "rule": len(tokens),
            "sheet": sum(len(words(row[field])) for field in FIELDS),
        }
    for group in GROUPS:
        entries = [row for row in rows if row["grupo"] == group and row["modo"] == "Base"]
        rules = [words(row["label"]) for row in entries]
        vocab = Counter(word for rule in rules for word in rule)
        groups[group] = distribution(len(rule) for rule in rules)
        groups[group].update(unique=len(vocab), vocabulary=dict(sorted(vocab.items())))
    return {"schema": 1, "groups": groups, "items": items}


def compare(report, baseline):
    if baseline["schema"] != report["schema"]:
        raise ValueError("A versão da contagem mudou. Revise a referência editorial.")
    changes = []
    for key in sorted(report["items"].keys() | baseline["items"].keys()):
        current = report["items"].get(key)
        previous = baseline["items"].get(key)
        if current != previous:
            changes.append({"id": key, "before": previous, "after": current})
    return changes


def review_text(report):
    lines = ["# Revisão das tooltips", "", f"Referência de {report['reference']}.",
             "", "| Família | Itens | Até 10 palavras | Mediana | P90 | Palavras diferentes |",
             "|---|---:|---:|---:|---:|---:|"]
    for name, g in report["groups"].items():
        lines.append(f"| {name} | {g['items']} | {g['short_share']:.0%} | "
                     f"{g['median']:g} | {g['p90']} | {g['unique']} |")
    lines += ["", "## Progresso das metas", ""]
    for name, limits in TARGETS.items():
        g = report["groups"][name]
        for key, limit in limits.items():
            label = {"median": "mediana", "p90": "P90", "short_share": "até 10 palavras"}[key]
            goal = f"pelo menos {limit:.0%}" if key == "short_share" else f"até {limit}"
            status = "atingida" if g["targets_met"][key] else "em andamento"
            lines.append(f"- {name}, {label} — {goal} ({status}).")
    lines += ["", "## Regras para revisar", ""]
    for item in report["review_over_20"]:
        lines.append(f"- {item['name']} — {item['rule']} palavras.")
    if not report["review_over_20"]:
        lines.append("Todas as regras base têm até 20 palavras.")
    lines += ["", "## Texto adicional na ficha", "",
              "| Cenário | Itens | Mediana adicional | Máximo adicional |", "|---|---:|---:|---:|"]
    for name, data in report["extra_sheet_words"].items():
        lines.append(f"| {name} | {data['samples']} | {data['median']:g} | {data['max']} |")
    lines += ["", "## Mudanças desde a referência", "",
              f"{len(report['changes'])} fichas com acréscimo, remoção ou mudança de nome ou contagem."]
    for entry in report["changes"]:
        before, after = entry["before"], entry["after"]
        def sizes(item):
            return f"{item['rule']} na descrição / {item['sheet']} na ficha" if item else "ausente"
        lines.append(f"- {entry['id']} — {sizes(before)} → {sizes(after)}.")
    for name, g in report["groups"].items():
        for key, verb in [("added_words","entraram"), ("removed_words","saíram")]:
            if g[key]:
                lines.append(f"- {name}, {verb} — " + ", ".join(g[key]) + ".")
    return "\n".join(lines) + "\n"


def write_report(directory, baseline_path):
    rows = json.loads((directory / "tooltip_catalog.json").read_text(encoding="utf8"))
    current = measure(rows)
    baseline = json.loads(Path(baseline_path).read_text(encoding="utf8"))
    current["changes"] = compare(current, baseline)
    current["reference"] = baseline["date"]
    current["targets"] = TARGETS
    summary = []
    for group in GROUPS:
        data = current["groups"][group]
        past = baseline["groups"][group]
        for key in ("median", "p90", "at_most_10", "words", "unique"):
            data.setdefault("delta", {})[key] = data[key] - past[key]
        data["added_words"] = sorted(set(data["vocabulary"]) - set(past["vocabulary"]))
        data["removed_words"] = sorted(set(past["vocabulary"]) - set(data["vocabulary"]))
        targets = TARGETS.get(group, {})
        data["targets_met"] = {k: data[k] >= v if k == "short_share" else data[k] <= v
                               for k, v in targets.items()}
        summary.append(f"{group}: mediana {data['median']:g}, P90 {data['p90']}, "
                       f"até 10 palavras {data['at_most_10']}/{data['items']}")
    current["review_over_20"] = sorted(
        ({"id": k, **v} for k,v in current["items"].items() if k.startswith("Base/") and v["rule"] > 20),
        key=lambda r: (-r["rule"], r["id"]))
    scenarios = {}
    for row in rows:
        if row["modo"] == "Base":
            continue
        suffix = "/" + row["grupo"] + "/" + row["id"].removeprefix("anomalous_")
        original = current["items"]["Base" + suffix]
        actual = current["items"]["/".join(row[k] for k in ("modo", "grupo", "id"))]
        scenarios.setdefault(row["modo"] + "/" + row["grupo"], []).append(actual["sheet"] - original["sheet"])
    current["extra_sheet_words"] = {
        name: {"samples": len(values), "median": median(values), "max": max(values)}
        for name, values in scenarios.items()}
    summary.append(f"{len(current['changes'])} fichas com mudança de nome ou contagem desde "
                   f"{baseline['date']}; {len(current['review_over_20'])} regras acima de 20 palavras.")
    (directory / "tooltip_metrics.json").write_text(
        json.dumps(current, indent=2, ensure_ascii=False), encoding="utf8")
    (directory / "tooltip_review.md").write_text(review_text(current), encoding="utf8")
    return summary
