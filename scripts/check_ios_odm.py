"""Read one clean TEST launch from stdin. Never persist or print SDK output."""
import json
import re
import sys


def check(lines):
    debug = linked = generated = disabled = False
    for line in lines:
        debug |= "I-ACS023009" in line
        linked |= "I-ACS023278" in line
        disabled |= "I-ACS023279" in line
        if debug and linked and "I-ACS023087" in line:
            match = re.search(r"_psmvalue_gads,\s*([A-Za-z0-9_+/=-]+)\s*$", line)
            if match:
                token = match[1]
                generated |= len(set(token)) > 1 and token.lower() not in {
                    "null", "nil", "undefined", "redacted", "private", "none"
                }
    return dict(debug=debug, linked=linked, generated=generated, disabled=disabled)


if __name__ == "__main__":
    status = check(sys.stdin)
    print(json.dumps(status))
    sys.exit(0 if status["generated"] and not status["disabled"] else 1)
