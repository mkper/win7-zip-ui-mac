#!/usr/bin/env python3
"""Show the paths selected in the local panel."""

import json
import sys


def main():
    request = json.load(sys.stdin)
    if request["apiVersion"] != 1 or request["commandID"] != "list":
        sys.exit("Unsupported command")
    paths = request["paths"]
    print(json.dumps({"message": "\n".join(paths) if paths else "No local files selected."}))


if __name__ == "__main__":
    main()
