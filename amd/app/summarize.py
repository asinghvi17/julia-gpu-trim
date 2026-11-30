"""Emit verifier summaries only; never infer 0/0 from a failed build."""
import pathlib
import re
import sys

log, label, code, destination = sys.argv[1:]
raw = pathlib.Path(log).read_text(errors="replace")
counts = re.findall(r"Trim verify finished with (\d+) errors?, (\d+) warnings?", raw)
if counts:
    errors, warnings = counts[-1]
elif code == "0":
    errors, warnings = "0", "0"
else:
    errors, warnings = "unavailable", "unavailable"
summary = f"{label}: exit={code} errors={errors} warnings={warnings}\n"
with pathlib.Path(destination).open("a", encoding="utf-8") as out:
    out.write(summary)
print(summary, end="")
