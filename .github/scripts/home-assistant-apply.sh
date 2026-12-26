# Runs inside the Terminal & SSH add-on of Home Assistant, sent by
# .github/tasks/home-assistant-deploy.yml. Applies /tmp/homelab-iac/new.
set -euo pipefail

config=${CONFIG_DIR:-/homeassistant}
work=${WORK_DIR:-/tmp/homelab-iac}

if [ ! -f "$config/configuration.yaml" ]; then
  echo "[ERROR] There is no configuration.yaml in $config"
  exit 1
fi

changed=()
restart=false
while IFS= read -r file; do
  if cmp -s "$work/new/$file" "$config/$file"; then continue; fi
  changed+=("$file")
  # Home Assistant reads dashboards again on its own, the rest only at startup.
  case "$file" in dashboards/*) ;; *) restart=true ;; esac
  diff -u "$config/$file" "$work/new/$file" 2>/dev/null || [ -f "$config/$file" ] || echo "[INFO] New file: $file"
done < <(cd "$work/new" && find . -type f | sed 's#^\./##' | sort)

if [ ${#changed[@]} -eq 0 ]; then
  echo "[INFO] No changes"
  exit 0
fi

rollback() {
  echo "[ERROR] Deploy failed, putting the previous files back"
  for file in "${changed[@]}"; do
    if [ -f "$work/old/$file" ]; then cp "$work/old/$file" "$config/$file"; else rm -f "$config/$file"; fi
  done
}
trap rollback ERR

for file in "${changed[@]}"; do
  if [ -f "$config/$file" ]; then
    mkdir -p "$(dirname "$work/old/$file")"
    cp "$config/$file" "$work/old/$file"
  fi
done
for file in "${changed[@]}"; do
  mkdir -p "$(dirname "$config/$file")"
  cp "$work/new/$file" "$config/$file"
done
echo "[INFO] Copied: ${changed[*]}"

if $restart; then
  echo "[INFO] Checking the configuration"
  ha core check < /dev/null
  echo "[INFO] Restarting Home Assistant"
  ha core restart < /dev/null
fi
echo "[INFO] Done"
