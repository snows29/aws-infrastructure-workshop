#!/bin/bash
set -euo pipefail

TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
INSTANCE_ID=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)

mkdir -p /opt/rehab-web
echo "rehab-day17 instance=${INSTANCE_ID} az=${AZ}" > /opt/rehab-web/index.html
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

# スケールアウト検証用のCPU負荷スクリプト（使い方: cpuload <秒数>。全vCPUで指定秒数だけ負荷をかける）
cat > /usr/local/bin/cpuload <<'EOF'
#!/bin/bash
SEC=${1:-600}
for i in $(seq "$(nproc)"); do
  timeout "$SEC" sh -c 'while :; do :; done' &
done
wait
EOF
chmod +x /usr/local/bin/cpuload

systemctl daemon-reload
systemctl enable --now rehab-web