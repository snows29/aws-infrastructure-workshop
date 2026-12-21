#!/bin/bash
set -euo pipefail

TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
INSTANCE_ID=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)

mkdir -p /opt/rehab-web
echo "rehab-day16 instance=${INSTANCE_ID} az=${AZ}" > /opt/rehab-web/index.html
echo "ok" > /opt/rehab-web/health

cat > /etc/systemd/system/rehab-web.service <<'EOF'
[Unit]
Description=rehab web (python http.server)
After=network.target

[Service]
ExecStart=/usr/bin/python3 -m http.server 80 --directory /opt/rehab-web
Restart=on-failure

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now rehab-web