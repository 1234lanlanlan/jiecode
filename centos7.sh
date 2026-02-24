#!/bin/bash
set -e

echo "===== CentOS 7 初始化开始 ====="

# ----------------------------
# 0. 系统校验
# ----------------------------
if ! grep -q "CentOS Linux release 7" /etc/redhat-release; then
  echo "❌ 当前系统不是 CentOS 7，脚本终止"
  exit 1
fi

# ----------------------------
# 1. 备份并配置 YUM Vault 源（幂等）
# ----------------------------
echo "[1/8] 配置 CentOS 7.9 Vault YUM 源..."

mkdir -p /etc/yum.repos.d/backup

# 仅首次备份
if [ ! -f /etc/yum.repos.d/backup/.backup_done ]; then
  mv /etc/yum.repos.d/*.repo /etc/yum.repos.d/backup/ 2>/dev/null || true
  touch /etc/yum.repos.d/backup/.backup_done
fi

cat > /etc/yum.repos.d/CentOS-Base.repo << 'EOF'
[base]
name=CentOS-7.9 - Base - Aliyun Vault
baseurl=https://mirrors.aliyun.com/centos-vault/7.9.2009/os/$basearch/
enabled=1
gpgcheck=0

[updates]
name=CentOS-7.9 - Updates - Aliyun Vault
baseurl=https://mirrors.aliyun.com/centos-vault/7.9.2009/updates/$basearch/
enabled=1
gpgcheck=0

[extras]
name=CentOS-7.9 - Extras - Aliyun Vault
baseurl=https://mirrors.aliyun.com/centos-vault/7.9.2009/extras/$basearch/
enabled=1
gpgcheck=0
EOF

cat > /etc/yum.repos.d/epel.repo << 'EOF'
[epel]
name=EPEL 7 - Aliyun
baseurl=https://mirrors.aliyun.com/epel/7/$basearch/
enabled=1
gpgcheck=0
EOF

yum clean all
yum makecache fast

# ----------------------------
# 2. 系统更新（可重复）
# ----------------------------
echo "[2/8] 更新系统..."
yum -y update || true

# ----------------------------
# 3. 安装并启动 Nginx（幂等）
# ----------------------------
echo "[3/8] 安装并启动 Nginx..."
yum install -y nginx

systemctl enable nginx
systemctl start nginx

# ----------------------------
# 4. SSH 优化（安全写法）
# ----------------------------
echo "[4/8] 优化 SSH 配置..."

SSHD_CONF="/etc/ssh/sshd_config"

grep -q "^UseDNS no" $SSHD_CONF || echo "UseDNS no" >> $SSHD_CONF
grep -q "^GSSAPIAuthentication no" $SSHD_CONF || echo "GSSAPIAuthentication no" >> $SSHD_CONF

systemctl restart sshd

# ----------------------------
# 5. 时间同步（Chrony 幂等）
# ----------------------------
echo "[5/8] 配置 Chrony 时间同步..."

yum install -y chrony

sed -i 's/^server .*centos.pool.ntp.org/server ntp.aliyun.com iburst/' /etc/chrony.conf

systemctl enable chronyd
systemctl restart chronyd

# ----------------------------
# 6. 防火墙（只放行必要端口）
# ----------------------------
echo "[6/8] 配置防火墙..."

yum install -y firewalld
systemctl enable firewalld
systemctl start firewalld

firewall-cmd --permanent --add-service=ssh
firewall-cmd --permanent --add-service=http
firewall-cmd --reload

# ----------------------------
# 7. sudo 用户配置（幂等）
# ----------------------------
echo "[7/8] 配置 test 用户 sudo 权限..."

if ! id test &>/dev/null; then
  useradd test
fi

echo "test ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/test
chmod 440 /etc/sudoers.d/test

# ----------------------------
# 8. 结果检查
# ----------------------------
echo "[8/8] 服务状态检查..."
systemctl is-active sshd nginx chronyd firewalld

echo "===== 初始化完成（可重复执行）====="
