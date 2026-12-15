#!/usr/bin/env bash
# Packages the Splunk app. The real allowlist (my home IPs) stays outside the repo.
set -euo pipefail
cd "$(dirname "$0")"
ALLOW="${TRUSTED_IPS_FILE:-$HOME/.lab4/trusted_ips.csv}"
[ -f "$ALLOW" ] || { echo "Missing $ALLOW (see app/lab4_ssh_detections/lookups/trusted_ips.csv.example)"; exit 1; }
python3 -c "import sys, xml.dom.minidom as m; [m.parse(f) for f in sys.argv[1:]]" \
  app/lab4_ssh_detections/default/data/ui/views/*.xml app/lab4_ssh_detections/default/data/ui/nav/*.xml
rm -rf build && mkdir -p build
cp -r app/lab4_ssh_detections build/
cp "$ALLOW" build/lab4_ssh_detections/lookups/trusted_ips.csv
rm -f build/lab4_ssh_detections/lookups/*.example
tar -czf lab4_ssh_detections.spl -C build lab4_ssh_detections
echo "OK -> $(pwd)/lab4_ssh_detections.spl"
tar -tzf lab4_ssh_detections.spl
