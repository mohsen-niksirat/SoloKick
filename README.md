<div align="center">

# ⚽ SoloKick

**Stylized 3D Mobile & PC Football Game — Single-Player Lock (5v5 / 7v7 / 11v11)**

[![Godot 4.7.2](https://img.shields.io/badge/Godot-4.7.2--stable-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Renderer](https://img.shields.io/badge/Renderer-GLES3%20(GL%20Compatibility)-22C55E)](#)
[![Platforms](https://img.shields.io/badge/Platforms-Android%20(arm64--v8a)%20%7C%20Windows-0EA5E9)](#)
[![Modes](https://img.shields.io/badge/Match%20Formats-5v5%20%7C%207v7%20%7C%2011v11%20%7C%20Boss%20Duel-F59E0B)](#)
[![Smoke Tests](https://img.shields.io/badge/Automated%20Tests-143%20Checks%20PASS-10B981)](test/solokick_check.gd)

**[English](#english) | [فارسی](#فارسی)**

</div>

---

## 📸 Visual Evolution Gallery

| Early Prototype (v0.0.0 → v0.1.2) | Broadcast HUD & MultiMesh Crowd (v1.0.0) |
| :---: | :---: |
| ![Early Evolution](docs/devlog-screenshots/01-v0.0.0-to-v0.1.2-collage.jpg) | ![Broadcast HUD](docs/devlog-screenshots/02-v1.0.0-broadcast.jpg) |

| Mobile PBR Turf, Woven Net & Pentagon Ball (v1.2.0) | 3D Match Setup, Locker Room & Hexagon Radar (v1.4.3) |
| :---: | :---: |
| ![PBR Turf](docs/devlog-screenshots/03-v1.2.0-pbr-turf.jpg) | ![Match Setup 3D](docs/devlog-screenshots/06-v1.4.3-match-setup-3d.jpg) |

<div align="center">
<img src="docs/devlog-screenshots/05-v1.4.3-mbappe-night.jpg" alt="Night Stadium Atmosphere" width="75%"/>
<br/>
<em>Night Stadium Atmosphere with Dynamic Floodlights & Mobile PBR Shaders</em>
</div>

---

<a id="english"></a>
## 🇬🇧 English

### Overview
**SoloKick** is a fast-paced, stylized 3D football (soccer) game built in **Godot 4.7.2-stable (GLES3 / GL Compatibility)** for **Android (`arm64-v8a`)** and **Windows PC**. Unlike traditional team-switching football games, SoloKick locks you into **one footballer** on the pitch — call for passes, make off-ball runs, bend power shots, defend your lane, and build your career from Bronze to Legend.

### Key Features

- **2.6.1** — Five-a-side support runs and finishing, refreshed stadiums and three live preview angles. [Attack trials and venue checks](docs/2.6.1-validation.md)
- **Match Day (2.6.0)** — Choose team size and tactics on the offline home screen. Open My Club to manage your player. See [offline controls, validation and next stages](docs/OFFLINE-ROADMAP.md).
- **Online market (2.5.0)** — [Start the market API](server/economy_api/README.md#online-market-in-250) and connect from Market. Upgrade and transfer players or sell kit licenses. A designer earns 70% per license. The club balance is separate from career credits.
- **Goal celebrations (2.5.0)** — Preview and equip Siu Jump, Knee Slide, Heart Hands and Backflip in Shop. League titles also unlock celebrations. [Android builds and QA](docs/v2-aaa-roadmap/2.5.0-validation.md)
- **Local face scan (2.4.0 preview)** — Start [the CPU service](server/economy_api/README.md#local-face-processor-240-preview), then use Look → AI Face Scan with a front and a three-quarter photo. Only the default rig supports this local face overlay.

- **Atlas FC (2.3.1)** — Equip this free rigged player in Shop. The mesh and skeleton are adapted from [Quaternius Universal Base Characters](https://quaternius.com/packs/universalbasecharacters.html) ([CC0](https://creativecommons.org/publicdomain/zero/1.0/)), via the [packaged GLB](https://github.com/programasweights/avatar/blob/main/ASSETS.md). SoloKick adds team kit materials and idle, walk, run and kick clips.

- **Custom Kit Designer (2.3.0)** — Open Customize Look and enable Custom Team Kit. Choose a pattern, collar, crest, sponsor and team colours. In online 5v5 the first occupied slot on each side supplies the kit. Similar colours trigger an away change.
- **⚽ Single-Player Lock & Match Formats**: Play **5v5**, **7v7**, or **11v11** with true positional/tactical AI (`GK`, `LB/CB/RB`, `CDM/CM/LM/RM`, `LW/RW/ST`) and strict 1-presser zonal defense.
- **🔥 Game Modes**:
  - **Offline League**: 5-matchday seasons with points, Champion trophy (`+500 CR`), Golden Goal Overtime, and **Penalty Shootouts**.
  - **1v1 Street Boss Duel**: 60-second high-intensity duels against iconic Star Players for `+200 CR` bounties.
  - **Free Practice Mode**: Instant 1vGK shooting & skill-dash training.
  - **Online Multiplayer (ENet UDP)**: Authoritative host/dedicated server (`--server`) with 25Hz world snapshots, 30Hz client inputs, 10-slot lobby, and instant AI bot backfill on disconnect.
- **🎮 Mobile-First Multi-Touch & PC Controls**:
  - Floating dynamic left-half joystick with **auto-sprint (>75% drag)**.
  - Independent multi-touch action buttons (`SHOOT` with charged power bar & Magnus curve, context-aware `PASS / CALL`, context-aware `SKILL DASH / TACKLE`).
  - **4 Cameras**: Third-Person, Broadcast, Pro High, Top-Down + cinematic Golazo Slow-Mo & Goal Zoom.
- **📊 Career, 5-Player Roster & Body-to-Stats**:
  - Manage up to 5 custom players with a live **360° 3D Locker Room**, **6-sided Hexagon Radar Chart (1–10 scale + OVR)**, and physical **Height/Build-to-Stats** trade-offs.
  - **Transfer Market**, **Stadium Upgrades** (Turf, Stands, Floodlights, Training), **Iconic Striped Kits** (Argentina, Brazil, Blaugrana, Rossoneri), **Mystery Packs**, **Quests**, and **Club Division Ranks** (`BRONZE` → `LEGEND`).
- **🌦️ Dynamic Stadiums & Weather**: Street Cage, Football Court, and Grand Stadium across **Day / Sunset / Night** and **Clear / Rain / Snow** with 1-draw-call `MultiMeshInstance3D` cheering crowds and thermal **Performance Mode (30/60 FPS)**.
- **🛡️ Economy & Optional Server Backend**: Runs in **Offline Local Career** mode by default (shared top-level wallet with atomic `.tmp`/`.bak` save safety). Includes an optional **FastAPI + SQLite/PostgreSQL ACID backend scaffold** (`server/economy_api/`) with Bearer token auth, HMAC-SHA256 match settlement, and atomic Escrow P2P trading (not yet wired to live production servers).

### Architecture & V2 AAA Roadmap
- **[Master Architecture & Roadmap](docs/00-MASTER-PLAN.md)**
- **[Server-Authoritative Economy & Marketplace](docs/05-marketplace-stadium-and-server-economy.md)**
- **[V2 AAA Master Roadmap](docs/v2-aaa-roadmap/00-V2-MASTER-ROADMAP.md)**
  - [01 — AI Face-to-3D Avatar Pipeline (Front + Side Photo)](docs/v2-aaa-roadmap/01-ai-face-to-3d-avatar-pipeline.md)
  - [02 — Custom Kit & Uniform Designer System](docs/v2-aaa-roadmap/02-custom-kit-designer-system.md)
  - [03 — AAA Football Physics, AnimationTree & Fouls](docs/v2-aaa-roadmap/03-aaa-football-physics-and-mechanics.md)

### Quick Start & Automated Testing
```bash
# 1. Open project in Godot 4.7.2-stable (or run directly)
godot --path .

# 2. Run the 143-check automated headless smoke test suite
godot --headless --path . -s res://test/solokick_check.gd

# 3. Launch headless dedicated ENet UDP server (port 7777)
godot --headless --path . -- --server

# 4. Run optional FastAPI authoritative economy backend
cd server/economy_api && pip install -r requirements.txt && uvicorn main:app --reload
```

---

<a id="فارسی"></a>
<div dir="rtl">

## 🇮🇷 فارسی

### معرفی پروژه
**SoloKick** یک بازی فوتبال سه‌بعدی سبک‌دار (Stylized 3D) ساخته‌شده با موتور **Godot 4.7.2-stable (GLES3 / GL Compatibility)** برای **اندروید (`arm64-v8a`)** و **ویندوز** است. در SoloKick شما کنترل **یک بازیکن مشخص** را در زمین به دست می‌گیرید؛ برای هم‌تیمی‌های هوش مصنوعی یا آنلاین پاس بخواهید، فضا بسازید، شوت‌های کات‌دار و قدرتی بزنید و از دسته برنز تا لجند صعود کنید.

### ویژگی‌های کلیدی
- **⚽ قفل روی یک بازیکن و فرمت‌های متنوع**: تجربه مسابقات **۵v۵، ۷v۷ و ۱۱v۱۱** با هوش مصنوعی پست‌محور واقعی (`GK`, `LB/CB/RB`, `CDM/CM/LM/RM`, `LW/RW/ST`) و قانون پرس هوشمند تک‌نفره.
- **🔥 حالت‌های بازی**:
  - **لیگ آفلاین (Offline League)**: فصل‌های ۵ بازی با امتیازگیری، جام قهرمانی (`+500 CR`)، وقت اضافه گل طلایی (**Golden Goal**) و **ضربات پنالتی**.
  - **دوئل استریت باس (1v1 Boss Duel)**: نبردهای ۶۰ ثانیه‌ای مقابل ستاره‌های بازی با جایزه `+200 CR`.
  - **تمرین آزاد (Free Practice)**: تمرین شوت‌زنی و دریبل ۱ به ۱ مقابل دروازه‌بان.
  - **مولتی‌پلیر آنلاین (ENet UDP)**: معماری سرور-محور (Host یا سرور اختصاصی `--server`) با اسنپ‌شات ۲۵Hz، ورودی کلاینت ۳۰Hz، لابی ۱۰ نفره و جایگزینی آنی بات هنگام قطع اتصال.
- **🎮 کنترل چندلمسی موبایل و کیبورد PC**:
  - جوی‌استیک شناور نیمه چپ صفحه با **دوی سریع خودکار (Auto-Sprint بالای ۷۵٪)**.
  - دکمه‌های مستقل Multi-Touch (`SHOOT` با نوار قدرت و کات مگنوس، `PASS / CALL` هوشمند، و `SKILL DASH / TACKLE`).
  - **۴ زاویه دوربین** (سوم‌شخص، پخش تلویزیونی، Pro High، از بالا) + اسلوموشن سینمایی گل و زوم دوربین.
- **📊 راستر ۵ بازیکن، نمودار رادار و فیزیک بدن**:
  - مدیریت ۵ اسلات بازیکن با **رختکن سه‌بعدی ۳۶۰ درجه**، **نمودار رادار شش‌ضلعی (مقیاس ۱ تا ۱۰ + OVR)** و تأثیر واقعی **قد و هیکل** روی سرعت، دریبل، قدرت شوت و تکل.
  - **بازار نقل‌وانتقالات (Transfer Market)**، **ارتقای استادیوم**، **کیت‌های راه‌راه کلاسیک** (آرژانتین، برزیل، بارسلونا، میلان)، **پک شانس (Mystery Pack)**، **ماموریت‌ها (Quests)** و **رنک باشگاه**.
- **🌦️ استادیوم‌ها و آب‌وهوای پویا**: زمین خیابانی، سالن فوتبال و استادیوم بزرگ در زمان‌های **روز / غروب / شب** و آب‌وهوای **صاف / بارانی / برفی** با تماشاگران `MultiMeshInstance3D` (فقط ۱ Draw Call) و حالت **Performance Mode (30/60 FPS)**.
- **🛡️ اقتصاد آفلاین و اسکفولد بک‌اند سرور**: به صورت پیش‌فرض در حالت **Offline Local Career** (با کیف پول مشترک و ذخیره اتمیک `.tmp`/`.bak`) اجرا می‌شود. شامل یک اسکفولد اختیاری **FastAPI + SQLite/PostgreSQL ACID** در مسیر `server/economy_api/` با احراز هویت Bearer Token، امضای HMAC-SHA256 و معامله اتمیک Escrow (هنوز به سرور آنلاین متصل نیست).

### مستندات معماری و نقشه راه V2 AAA
- **[سند معماری و نقشه راه اصلی](docs/00-MASTER-PLAN.md)**
- **[معماری اقتصاد سرور-محور و مارکت‌پلیس](docs/05-marketplace-stadium-and-server-economy.md)**
- **[نقشه راه جامع نسخه V2 AAA](docs/v2-aaa-roadmap/00-V2-MASTER-ROADMAP.md)**
  - [۰۱ — پایپ‌لاین هوش مصنوعی تبدیل عکس (تمام‌رخ + نیم‌رخ) به آواتار سه‌بعدی](docs/v2-aaa-roadmap/01-ai-face-to-3d-avatar-pipeline.md)
  - [۰۲ — سیستم طراحی اختصاصی لباس و کیت تیم](docs/v2-aaa-roadmap/02-custom-kit-designer-system.md)
  - [۰۳ — فیزیک فوتبال AAA، سیستم AnimationTree و خطاها](docs/v2-aaa-roadmap/03-aaa-football-physics-and-mechanics.md)

### اجرای سریع و تست خودکار
برای اجرای پروژه در **Godot 4.7.2-stable** کافی است فایل `project.godot` را باز کنید یا دستور تست خودکار (۱۴۳ تست) را اجرا نمایید:

</div>

```bash
godot --headless --path . -s res://test/solokick_check.gd
```
