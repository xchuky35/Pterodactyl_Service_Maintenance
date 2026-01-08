#!/bin/bash
set -Eeuo pipefail

# =========================
# Renk Paleti
# =========================
RED='\033[1;31m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
MAGENTA='\033[1;35m'
CYAN='\033[1;36m'
WHITE='\033[1;37m'
NC='\033[0m'

# =========================
# Ayarlar
# =========================
PTERO_DIR_DEFAULT="/var/www/pterodactyl"
PTERO_DIR="${PTERO_DIR_DEFAULT}"

PANEL_USER_DEFAULT="www-data"
PANEL_GROUP_DEFAULT="www-data"
PANEL_USER="${PANEL_USER_DEFAULT}"
PANEL_GROUP="${PANEL_GROUP_DEFAULT}"

# Log temizleme kapsamı
LOG_PATH_REL="storage/logs"
LOG_GLOB="*.log"

# Redis restart: auto|yes|no
RESTART_REDIS="auto"

# =========================
# Hata Yakalama
# =========================
on_error() {
  echo -e "\n${RED}❌ Hata oluştu.${NC}"
  echo -e "${YELLOW}Satır:${NC} $1"
  echo -e "${YELLOW}Komut:${NC} $2"
  echo -e "${CYAN}İpucu:${NC} nginx/php-fpm/pteroq loglarını kontrol et:"
  echo -e "  ${WHITE}-${NC} journalctl -u nginx -e"
  echo -e "  ${WHITE}-${NC} journalctl -u php8.1-fpm -e (veya php8.2-fpm/php8.3-fpm)"
  echo -e "  ${WHITE}-${NC} journalctl -u pteroq -e"
}
trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR

# =========================
# Yardımcılar
# =========================
require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo -e "${RED}❌ Bu script root ile çalışmalı.${NC}"
    echo -e "${YELLOW}Kullanım:${NC} sudo bash $0"
    exit 1
  fi
}

find_ptero_dir() {
  if [[ -d "${PTERO_DIR_DEFAULT}" && -f "${PTERO_DIR_DEFAULT}/artisan" ]]; then
    PTERO_DIR="${PTERO_DIR_DEFAULT}"
    return 0
  fi

  for d in /var/www/pterodactyl /var/www/panel /var/www/html/pterodactyl; do
    if [[ -d "$d" && -f "$d/artisan" ]]; then
      PTERO_DIR="$d"
      return 0
    fi
  done

  echo -e "${RED}❌ Pterodactyl panel dizini bulunamadı (artisan yok).${NC}"
  exit 1
}

php_bin_detect() {
  for p in php8.3 php8.2 php8.1 php; do
    if command -v "$p" >/dev/null 2>&1; then
      echo "$p"
      return 0
    fi
  done
  echo "php"
}

svc_restart_if_exists() {
  local s="$1"
  if systemctl list-unit-files --type=service 2>/dev/null | awk '{print $1}' | grep -qx "${s}.service"; then
    systemctl restart "$s"
    return 0
  fi
  return 1
}

svc_is_active() {
  local s="$1"
  systemctl is-active --quiet "$s"
}

human_dir_size() {
  local path="$1"
  du -sh "$path" 2>/dev/null | awk '{print $1}' || echo "N/A"
}

panel_env_detect_user_group() {
  # Debian/Ubuntu genelde www-data; bazı sistemlerde nginx olabilir.
  # Dizin mevcutsa sahipliğe bakıp otomatik yakalamaya çalışır.
  if [[ -d "${PTERO_DIR}" ]]; then
    local owner group
    owner="$(stat -c '%U' "${PTERO_DIR}" 2>/dev/null || echo "${PANEL_USER_DEFAULT}")"
    group="$(stat -c '%G' "${PTERO_DIR}" 2>/dev/null || echo "${PANEL_GROUP_DEFAULT}")"
    # root ise override etme
    if [[ "$owner" != "root" ]]; then PANEL_USER="$owner"; fi
    if [[ "$group" != "root" ]]; then PANEL_GROUP="$group"; fi
  fi
}

quick_status() {
  local phpbin
  phpbin="$(php_bin_detect)"

  echo -e "${CYAN}--- Hızlı Durum ---${NC}"
  echo -e "${WHITE}Panel Dizini:${NC} ${YELLOW}${PTERO_DIR}${NC}"
  echo -e "${WHITE}Owner:Group:${NC} ${YELLOW}${PANEL_USER}:${PANEL_GROUP}${NC}"
  echo -e "${WHITE}Log Boyutu:${NC} ${YELLOW}$(human_dir_size "${PTERO_DIR}/${LOG_PATH_REL}")${NC}"
  echo -e "${WHITE}Disk (/var):${NC} ${YELLOW}$(df -h /var | awk 'NR==2{print $5 " dolu, " $4 " boş"}')${NC}"
  echo -e "${WHITE}PHP:${NC} ${YELLOW}$($phpbin -v 2>/dev/null | head -n1 || true)${NC}"

  for s in nginx pteroq; do
    if systemctl list-unit-files --type=service 2>/dev/null | awk '{print $1}' | grep -qx "${s}.service"; then
      if svc_is_active "$s"; then
        echo -e "${WHITE}${s}:${NC} ${GREEN}active${NC}"
      else
        echo -e "${WHITE}${s}:${NC} ${RED}inactive${NC}"
      fi
    fi
  done
  echo -e "${CYAN}-------------------${NC}\n"
}

# =========================
# İşlemler
# =========================
log_temizle() {
  local phpbin
  phpbin="$(php_bin_detect)"

  echo -e "\n${RED}➔ Loglar ve Laravel cache temizleniyor...${NC}"
  sleep 1

  [[ -f "${PTERO_DIR}/artisan" ]] || { echo -e "${RED}❌ artisan yok: ${PTERO_DIR}${NC}"; return 1; }

  # Log temizliği
  if compgen -G "${PTERO_DIR}/${LOG_PATH_REL}/${LOG_GLOB}" >/dev/null; then
    rm -f "${PTERO_DIR}/${LOG_PATH_REL}/${LOG_GLOB}"
    echo -e "${GREEN}✔ Loglar temizlendi.${NC}"
  else
    echo -e "${YELLOW}ℹ Temizlenecek log bulunamadı.${NC}"
  fi

  cd "${PTERO_DIR}"

  # Laravel clear
  "$phpbin" artisan view:clear || true
  "$phpbin" artisan route:clear || true
  "$phpbin" artisan config:clear || true
  "$phpbin" artisan cache:clear || true

  # Queue/compiled cache temizliği (çoğu kurulumda faydalı)
  "$phpbin" artisan event:clear 2>/dev/null || true

  echo -e "${GREEN}✔ Laravel önbellekleri temizlendi.${NC}"
}

servis_reset() {
  local phpbin
  phpbin="$(php_bin_detect)"

  echo -e "\n${GREEN}➔ Panel servisleri resetleniyor (Nginx/PHP-FPM/Queue)...${NC}"
  sleep 1

  # PHP-FPM (hangisi varsa)
  systemctl restart php8.1-fpm 2>/dev/null || \
  systemctl restart php8.2-fpm 2>/dev/null || \
  systemctl restart php8.3-fpm 2>/dev/null || \
  systemctl restart php-fpm 2>/dev/null || true

  # Nginx
  systemctl restart nginx 2>/dev/null || true

  # Redis (opsiyonel)
  if [[ "${RESTART_REDIS}" == "yes" ]]; then
    svc_restart_if_exists redis-server || svc_restart_if_exists redis || true
  elif [[ "${RESTART_REDIS}" == "auto" ]]; then
    svc_restart_if_exists redis-server || svc_restart_if_exists redis || true
  fi

  # Pteroq (queue worker) varsa
  svc_restart_if_exists pteroq || true

  # Laravel queue restart (varsa)
  if [[ -f "${PTERO_DIR}/artisan" ]]; then
    cd "${PTERO_DIR}"
    "$phpbin" artisan queue:restart || true
  fi

  echo -e "${GREEN}✔ Servis reset tamamlandı!${NC}"
}

izin_ver() {
  echo -e "\n${BLUE}➔ Panel izinleri onarılıyor...${NC}"
  sleep 1

  [[ -d "${PTERO_DIR}" ]] || { echo -e "${RED}❌ Dizin yok: ${PTERO_DIR}${NC}"; return 1; }

  # Panel root sahipliği
  chown -R "${PANEL_USER}:${PANEL_GROUP}" "${PTERO_DIR}"

  # Kritik dizinler (Laravel)
  chmod -R 755 "${PTERO_DIR}/storage" "${PTERO_DIR}/bootstrap/cache"

  # storage ve cache yazılabilir olmalı
  chmod -R 775 "${PTERO_DIR}/storage" "${PTERO_DIR}/bootstrap/cache"

  # Güvenlik: .env okunabilir, yazılabilir olmasın
  if [[ -f "${PTERO_DIR}/.env" ]]; then
    chmod 640 "${PTERO_DIR}/.env" || true
    chown "${PANEL_USER}:${PANEL_GROUP}" "${PTERO_DIR}/.env" || true
  fi

  echo -e "${GREEN}✔ İzinler onarıldı.${NC}"
}

optimize_et() {
  local phpbin
  phpbin="$(php_bin_detect)"

  echo -e "\n${MAGENTA}➔ Laravel optimize uygulanıyor (prod için)...${NC}"
  sleep 1

  [[ -f "${PTERO_DIR}/artisan" ]] || { echo -e "${RED}❌ artisan yok: ${PTERO_DIR}${NC}"; return 1; }
  cd "${PTERO_DIR}"

  # config/route/view cache üretir (performans + stabilite)
  "$phpbin" artisan config:cache
  "$phpbin" artisan route:cache || true   # bazı kurulumlarda route cache sorun çıkarabilir, o yüzden true
  "$phpbin" artisan view:cache || true

  echo -e "${GREEN}✔ Optimize tamamlandı.${NC}"
}

health_check() {
  echo -e "\n${CYAN}➔ Panel hızlı kontrol...${NC}"
  sleep 1

  echo -e "${WHITE}Nginx:${NC}"
  nginx -t 2>&1 | sed 's/^/  /' || true

  echo -e "${WHITE}Servisler:${NC}"
  for s in nginx php8.1-fpm php8.2-fpm php8.3-fpm php-fpm pteroq redis redis-server; do
    if systemctl list-unit-files --type=service 2>/dev/null | awk '{print $1}' | grep -qx "${s}.service"; then
      if systemctl is-active --quiet "$s"; then
        echo -e "  ${GREEN}✔${NC} ${s} active"
      else
        echo -e "  ${RED}✖${NC} ${s} inactive"
      fi
    fi
  done

  echo -e "${YELLOW}Cron notu:${NC} Pterodactyl için cron satırı genelde şöyle olur:"
  echo -e "  ${WHITE}* * * * * php ${PTERO_DIR}/artisan schedule:run >> /dev/null 2>&1${NC}"
}

full_bakim() {
  log_temizle
  izin_ver
  servis_reset
  optimize_et
  health_check
}

# =========================
# Ana
# =========================
require_root
find_ptero_dir
panel_env_detect_user_group

while true; do
  clear
  echo -e "${MAGENTA}##########################################################${NC}"
  echo -e "${CYAN}        CHUKY PTERODACTYL PANEL BAKIM & OPTİMİZASYON      ${NC}"
  echo -e "${WHITE}Powered by: ${YELLOW}https://alpify.com.tr${NC}"
  echo -e "${MAGENTA}##########################################################${NC}\n"

  quick_status

  echo -e "${WHITE}[1]${NC} ${RED}🧹 Logları & Cache Temizle${NC} (Artisan Clear)"
  echo -e "${WHITE}[2]${NC} ${GREEN}🔄 Panel Servis Reset${NC} (Nginx, PHP-FPM, Pteroq, Redis*)"
  echo -e "${WHITE}[3]${NC} ${BLUE}🔑 Panel İzin Onar${NC} (storage/cache + .env)"
  echo -e "${WHITE}[4]${NC} ${MAGENTA}⚡ FULL PANEL BAKIM${NC} (Temizle + İzin + Reset + Optimize + Check)"
  echo -e "${WHITE}[5]${NC} ${YELLOW}🧠 Optimize Et${NC} (config/route/view cache)"
  echo -e "${WHITE}[6]${NC} ${CYAN}🩺 Health Check${NC} (nginx -t + servis durumu)"
  echo -e "${WHITE}[0]${NC} ❌ ÇIKIŞ\n"

  echo -e "${CYAN}----------------------------------------------------------${NC}"
  echo -ne "${YELLOW}İşlem Seçiniz: ${NC}"
  read -r secim

  case "${secim}" in
    1) log_temizle ;;
    2) servis_reset ;;
    3) izin_ver ;;
    4) full_bakim ;;
    5) optimize_et ;;
    6) health_check ;;
    0)
      echo -e "\n${YELLOW}Alpify'ı tercih ettiğiniz için teşekkürler. İyi çalışmalar.${NC}"
      exit 0
      ;;
    *)
      echo -e "\n${RED}❌ Geçersiz seçim!${NC}"
      sleep 1
      ;;
  esac
  
# =========================
# 2026 - Chuky - Pterodactyl Discord : charless.35
# =========================

  echo -e "\n${CYAN}Menüye dönmek için [Enter] basın...${NC}"
  read -r
done
