#!/usr/bin/env bash
# Checks home-assistant/ with Home Assistant itself. Runs inside its image.
#
#   home-assistant-validate.sh home-assistant
set -euo pipefail

config=$(mktemp -d)
trap 'rm -rf "$config"' EXIT
cp -r "$1"/. "$config"
cat > "$config/configuration.yaml" <<'YAML'
homeassistant:
  packages: !include_dir_named packages
YAML

# check_config prints the errors but exits with 0 for some of them.
python3 -m homeassistant --script check_config -c "$config" | tee "$config/check.log"
if grep -qiE 'failed config|incorrect config|general errors' "$config/check.log"; then
  echo "[ERROR] Home Assistant rejects the configuration"
  exit 1
fi

python3 - "$config" <<'PY'
import pathlib, sys
from jinja2 import Environment, TemplateError
from homeassistant.util.yaml import load_yaml_dict

config, failed = pathlib.Path(sys.argv[1]), False
env = Environment(extensions=["jinja2.ext.loopcontrols", "jinja2.ext.do"])

def templates(node):
    if isinstance(node, dict):
        node = list(node.values())
    if isinstance(node, list):
        for item in node:
            yield from templates(item)
    elif isinstance(node, str) and ("{{" in node or "{%" in node):
        yield node

def check(path, text):
    global failed
    try:
        env.parse(text)
    except TemplateError as error:
        failed = True
        print(f"[ERROR] {path.relative_to(config)}: {error}")

for path in sorted(config.glob("dashboards/*.yaml")):
    dashboard = load_yaml_dict(str(path))
    if not dashboard.get("views"):
        failed = True
        print(f"[ERROR] {path.relative_to(config)}: it has no views")
    for text in templates(dashboard):
        check(path, text)
for path in sorted(config.glob("custom_templates/*.jinja")):
    check(path, path.read_text())
sys.exit(failed)
PY
echo "[INFO] Configuration, dashboards and templates are valid"
