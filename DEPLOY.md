# Hướng dẫn Deploy `discord_judge` lên Google Cloud (Always Free)

Hướng dẫn này giúp bạn đưa toàn bộ dự án lên **Google Cloud Compute Engine** (gói miễn phí `e2-micro` — 1 GB RAM) với đầy đủ tính năng: **Docker Sandbox (`python:3.12-alpine`) chấm code thật**, **MySQL**, **FastAPI (`/admin`)**, và **Discord Bot**.

---

## Tại sao cấu hình như vậy?
- **Docker chạy thẳng trên máy ảo (Host Docker)**: Khi chấm bài, `sandbox_worker.py` tạo và xóa container `python:3.12-alpine` trực tiếp trên máy ảo (chỉ đọc `/app`, tắt mạng, giới hạn 256MB RAM, timeout 1–2s).
- **MySQL 8.0 (`docker-compose.mysql.yml`)**: Chạy trong container riêng, giới hạn 384MB RAM và chỉ mở nội bộ `127.0.0.1:3306`.
- **Swap 2 GB tự động**: Script cài đặt tự tạo thêm 2 GB bộ nhớ ảo (swap) để máy ảo 1 GB RAM chạy mượt mà, không bị treo.
- **FastAPI + Bot chạy 24/7 (`systemd`) + Nginx cổng `80`**: Giúp nhà tuyển dụng mở thẳng `http://<IP-CUA-BAN>/admin` trên trình duyệt.

---

## Bước 1: Tạo máy ảo miễn phí trên Google Cloud (VM Instance)

1. Vào **Google Cloud Console** → tìm **Compute Engine** → **VM instances** → bấm **Create Instance**.
2. Chọn đúng cấu hình **Always Free** để không bị tính phí:
   - **Region (Khu vực)**: Chọn **`us-west1` (Oregon)**, **`us-central1` (Iowa)**, hoặc **`us-east1` (South Carolina)**.
   - **Machine type**: Chọn **`e2-micro`** (2 vCPU, 1 GB RAM).
   - **Boot disk (Ổ cứng & Hệ điều hành)**: Bấm Change → chọn **Ubuntu** phiên bản **Ubuntu 22.04 LTS** hoặc **Ubuntu 24.04 LTS**, loại **Standard persistent disk**, dung lượng **30 GB**.
   - **Firewall**: Tích chọn **Allow HTTP traffic** (để mở cổng `80` cho trang `/admin`).
3. Bấm **Create** và đợi khoảng 1 phút để máy ảo khởi động.

---

## Bước 2: Mở SSH trên trình duyệt và kéo code

Ở danh sách **VM instances**, bấm nút **SSH** ngay bên cạnh máy ảo vừa tạo (Google mở sẵn cửa sổ terminal trên trình duyệt, không cần cài thêm phần mềm).

Trong cửa sổ terminal vừa mở, gõ lần lượt:

```bash
git clone <link-repo-github-cua-ban> discord_judge
cd discord_judge
cp .env.example .env
nano .env
```

Điền các thông tin bí mật của bạn vào `.env` (chú ý mật khẩu trong `DATABASE_URL` phải giống `MYSQL_ROOT_PASSWORD`):

```env
DATABASE_URL=mysql+pymysql://root:MAT_KHAU_CUA_BAN@127.0.0.1:3306/discord_judge_db
MYSQL_ROOT_PASSWORD=MAT_KHAU_CUA_BAN
API_URL=http://127.0.0.1:8000/api
GEMINI_API_KEY=your_gemini_api_key
DISCORD_BOT_TOKEN=your_discord_bot_token
SMTP_EMAIL=your_email@gmail.com
SMTP_PASSWORD=your_16_char_gmail_app_password
```

*(Trong `nano`, bấm `Ctrl + O` rồi `Enter` để lưu, sau đó `Ctrl + X` để thoát).*

---

## Bước 3: Chạy 1 lệnh cài đặt tự động

Chạy lệnh sau để script tự lo toàn bộ phần còn lại (tạo swap 2 GB, cài Docker & Nginx, kéo `python:3.12-alpine`, bật MySQL, cài thư viện Python, chạy FastAPI & Bot 24/7):

```bash
sudo bash deploy/setup_vps.sh
```

Cuối script sẽ in ra sẵn đường dẫn trang quản trị dạng `http://<IP-CONG-KHAI>/admin`.

---

## Bước 4: Kiểm tra hoạt động

1. Mở trình duyệt vào `http://<IP-CONG-KHAI>/admin` (lưu ý dùng **`http://`**, không phải `https://`).
2. Vào kênh Discord gõ `*problems` và `*submit <id> <code>` để kiểm tra Docker chấm bài chạy thật.

### Lệnh kiểm tra / xem log khi cần

```bash
# Check status of the FastAPI server and Discord bot
sudo systemctl status discord-judge-api discord-judge-bot --no-pager

# Watch live logs if the API or bot has an error
sudo journalctl -u discord-judge-api -f
sudo journalctl -u discord-judge-bot -f

# Check that the MySQL container is running
docker ps
```
