# SoloKick — معماری اقتصاد سرور-محور، مارکت‌پلیس بازیکنان، استادیوم و امنیت ضد-کرک
*(Server-Authoritative Meta Economy, Player Marketplace, Stadium Upgrades & Anti-Crack Architecture)*

این سند معماری کامل متا-اقتصاد بازی **SoloKick** (در سبک Dream League Soccer / DLS) را مشخص می‌کند تا از روز اول **۱۰۰٪ ضد-کرک، ضد-تقلب و مقیاس‌پذیر** باشد.

---

## ۱. اصل طلایی: جداسازی مطلق آفلاین و آنلاین (Strict Offline / Online Separation)

برای اینکه هیچ کاربر یا ابزار تقلبی (مثل Lucky Patcher، GameGuardian یا ویرایش فایل JSON محلی) نتواند به اقتصاد آنلاین آسیب بزند، دو دنیای کاملاً جدا تعریف می‌شود:

| ویژگی | حالت آفلاین (`Offline Career`) | حالت آنلاین (`Online Club & Marketplace`) |
|---|---|---|
| **محل ذخیره داده** | `user://saves/profiles.json` (روی دستگاه کاربر) | **PostgreSQL** روی سرور مرکزی (Authoritative) |
| **اعتبار سکه و بازیکن** | فقط برای بازی آفلاین و تمرین | قابل استفاده در مسابقات آنلاین، مارکت‌پلیس و رنکینگ |
| **انتقال از آفلاین به آنلاین** | **ممنوع (Never Allowed)** | هر بازیکن آنلاین فقط روی سرور ساخته یا خریداری می‌شود |
| **کلاینت گودو (Godot)** | `LocalEconomyGateway` | `ServerEconomyGateway` (REST / WebSocket + JWT) |

> **قانون کلیدی:** کلاینت (موبایل کاربر) **هرگز** صاحبِ موجودی سکه، لیست بازیکنان آنلاین، یا نتیجه مسابقه آنلاین نیست؛ کلاینت صرفاً یک **نمایشگر (View)** و **فرستنده درخواست (Intent)** است.

---

## ۲. سیستم مارکت‌پلیس بازیکنان (Player Marketplace — P2P + Official Stars)

### ۲.۱. فروش و خرید بازیکنان بین کاربران (P2P Escrow Trading)
کاربران می‌توانند بازیکنان ارتقایافته و شخصی‌سازی‌شده خود (همراه با `PlayerAppearance` DNA و آمار `attributes`) را در مارکت‌پلیس برای فروش بگذارند.

برای جلوگیری از **باگ تکثیر آیتم (Item Duplication Exploit)** یا **تراکنش نیمه‌کاره**، تمام معاملات با مکانیزم **Escrow اتمیک (Atomic SQL Transaction)** انجام می‌شوند:

1. **ثبت آگهی (`POST /market/listings`)**:
   - سرور با `SELECT ... FOR UPDATE` ردیف بازیکن را قفل می‌کند.
   - بررسی می‌کند کاربر مالک بازیکن است، بازیکن در ترکیب فعال (Active Match) نیست، و حداقل ۱ بازیکن دیگر در راستر باقی می‌ماند.
   - وضعیت بازیکن به `IN_ESCROW` تغییر می‌کند (دیگر قابل بازی یا فروش مجدد نیست).
   - یک رکورد در جدول `market_listings` با قیمت مشخص و زمان انقضا (مثلاً ۴۸ ساعت) ثبت می‌شود.
2. **خرید بازیکن (`POST /market/listings/{id}/buy`)**:
   - در یک تراکنش واحد `BEGIN ... COMMIT`:
     - قفل کردن ردیف آگهی (`FOR UPDATE`) و بررسی `status = 'ACTIVE'`.
     - قفل کردن کیف پول خریدار و فروشنده (به ترتیب `user_id` صعودی برای جلوگیری از Deadlock!).
     - بررسی `buyer.credits >= listing.price`.
     - کسر مبلغ از خریدار، کسر کارمزد مارکت (مثلاً **۵٪ Market Tax** برای کنترل تورم اقتصاد)، و واریز **۹۵٪** به فروشنده.
     - تغییر `owner_user_id` بازیکن به خریدار و تغییر وضعیت به `OWNED`.
     - ثبت دو ردیف در `wallet_ledger` (دفتر کل تغییرناپذیر تراکنش‌ها) با کلید `idempotency_key`.
3. **بازیکنان ستاره رسمی (Official Stars)**:
   - بازیکنان ویژه با مدل سه‌بعدی اختصاصی (`custom_model_id: "res://assets/stars/star_01.glb"`) توسط سرور در ویترین رسمی یا پک‌های فصلی عرضه می‌شوند.

---

## ۳. سیستم ارتقای استادیوم و امکانات (Stadium & Facility Upgrades)

ارتقای استادیوم علاوه بر زیبایی بصری در `Pitch5v5.gd`، مستقیماً به اقتصاد و پیشرفت بازیکن متصل است:

| بخش | سطوح | تأثیر گیم‌پلی / اقتصادی | تأثیر بصری در `Pitch5v5` |
|---|---|---|---|
| **سکوهای تماشاگران (`stands_level`)** | ۱ تا ۵ | افزایش درآمد بلیت پس از هر مسابقه (`+15%` تا `+75%` سکه) | افزایش ردیف سکوها، سقف استادیوم و تراکم تماشاگر |
| **چمن و زمین (`pitch_level`)** | ۱ تا ۵ | کاهش افت استامینا در طول مسابقه | طرح‌های متنوع چمن و خطوط باکیفیت‌تر |
| **نورافکن‌ها (`lights_level`)** | ۱ تا ۵ | آزادسازی مسابقات شبانه (Night Mode) با جایزه XP بیشتر | دکل‌های مدرن‌تر و نورپردازی شبانه |
| **کمپ تمرین (`training_level`)** | ۱ تا ۵ | تخفیف هزینه ارتقای Statها (`-5%` تا `-20%`) + XP بیشتر | نمایش در منوی Upgrade Lab |

تمام ارتقاها فقط از طریق `POST /club/facilities/upgrade` روی سرور اعتبارسنجی و اعمال می‌شوند.

---

## ۴. فروشگاه و آیتم‌های تزئینی (Shop & Cosmetics)

آیتم‌های غیر-تأثیرگذار بر تعادل (Zero Pay-to-Win) برای درآمدزایی سالم:
- **کیت‌ها و پیراهن‌ها (`kits`)**: طرح‌های اختصاصی تیم، شورت و جوراب.
- **توپ‌ها (`balls`)**: طرح‌های کلاسیک، نئونی، طلایی و افکت دنباله توپ.
- **نشان باشگاه (`badges`)**: نمایش کنار اسم تیم در Scoreboard و Lobby.
- **شادی پس از گل (`celebrations`)**: انیمیشن‌های ویژه هنگام گلزنی.

---

## ۵. معماری امنیت و ضد-کرک (Anti-Crack & Server-Side Security)

### ۵.۱. چرا ابزارهایی مثل Lucky Patcher و GameGuardian کار نمی‌کنند؟
1. **عدم اعتماد به کلاینت در موجودی و قیمت**:
   - حتی اگر کاربر با GameGuardian عدد `credits` را در حافظه RAM گوشی به `999,999` تغییر دهد، هنگام ارسال درخواست خرید یا ارتقا، سرور موجودی واقعی را از **PostgreSQL** می‌خواند و درخواست را با خطای `402 Insufficient Funds` رد می‌کند.
2. **جلوگیری از پکت‌های جعلی پایان مسابقه (Fake Match-End Packets)**:
   - در مسابقات آنلاین، **Dedicated Game Server (Godot Headless `--server`)** که روی سرور خودمان اجرا می‌شود، مرجع اصلی نتیجه است.
   - وقتی مسابقه تمام می‌شود، خود Game Server نتیجه را با یک **امضای دیجیتال HMAC-SHA256** (با کلید محرمانه `SERVER_SHARED_SECRET` که هرگز در APK کلاینت نیست) به Backend API ارسال می‌کند (`POST /internal/matches/settle`).
   - بنابراین کلاینت هیچ راهی برای ارسال «من ۱۰-۰ بردم!» ندارد.
3. **جلوگیری از خرید درون‌برنامه‌ای جعلی (Lucky Patcher / Fake IAP)**:
   - هر خرید از کافه‌بازار / مایکت / Google Play فقط پس از **تأیید سرور-به-سرور (Server-to-Server Receipt Verification)** با API رسمی استور و ثبت `purchase_token` یکتا در دیتابیس، سکه را به کیف پول اضافه می‌کند.
4. **جلوگیری از Replay Attack و Spam**:
   - استفاده از `JWT Access Token` کوتاه‌عمر + `Refresh Token`.
   - استفاده از `idempotency_key` (UUID) روی تمام درخواست‌های مالی تا ارسال هم‌زمان دو درخواست خرید، باعث کسر یا دریافت دوگانه نشود.
   - اعمال **Rate Limiting** (مثلاً با Redis) روی تمام Endpointها.

---

## ۶. طرحواره دیتابیس (PostgreSQL Schema Blueprint)

```sql
-- 1. حساب کاربری و کیف پول
CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    username        VARCHAR(32) UNIQUE NOT NULL,
    password_hash   TEXT NOT NULL,
    credits         BIGINT NOT NULL DEFAULT 200 CHECK (credits >= 0),
    gems            BIGINT NOT NULL DEFAULT 0   CHECK (gems >= 0),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. دفتر کل تغییرناپذیر تراکنش‌ها (Immutable Ledger)
CREATE TABLE wallet_ledger (
    id              BIGSERIAL PRIMARY KEY,
    user_id         UUID NOT NULL REFERENCES users(id),
    delta_credits   BIGINT NOT NULL,
    reason          VARCHAR(48) NOT NULL, -- 'MATCH_REWARD', 'STAT_UPGRADE', 'MARKET_BUY', 'MARKET_SELL', 'STADIUM_UPGRADE'
    ref_id          TEXT,
    idempotency_key VARCHAR(64) UNIQUE NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. بازیکنان آنلاین (شامل DNA ظاهری + Statها)
CREATE TABLE players (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_user_id   UUID NOT NULL REFERENCES users(id),
    name            VARCHAR(32) NOT NULL,
    role            VARCHAR(8)  NOT NULL CHECK (role IN ('GK', 'DEF', 'MID', 'FWD')),
    jersey_number   SMALLINT    NOT NULL CHECK (jersey_number BETWEEN 1 AND 99),
    xp              INT         NOT NULL DEFAULT 0,
    level           SMALLINT    NOT NULL DEFAULT 1,
    attributes      JSONB       NOT NULL, -- {"speed":50,"shot":50,"pass":50,"dribble":50,"stamina":50,"tackling":50}
    appearance      JSONB       NOT NULL, -- {"height_scale":1.0,"build_scale":1.0,"skin_tone":"#E0AC69",...,"custom_model_id":""}
    status          VARCHAR(16) NOT NULL DEFAULT 'OWNED' CHECK (status IN ('OWNED', 'IN_ESCROW', 'LOCKED_IN_MATCH')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. آگهی‌های مارکت‌پلیس (Escrow)
CREATE TABLE market_listings (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    player_id       UUID NOT NULL UNIQUE REFERENCES players(id),
    seller_user_id  UUID NOT NULL REFERENCES users(id),
    price_credits   BIGINT NOT NULL CHECK (price_credits > 0),
    status          VARCHAR(16) NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'SOLD', 'CANCELLED', 'EXPIRED')),
    expires_at      TIMESTAMPTZ NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 5. امکانات استادیوم و باشگاه
CREATE TABLE club_facilities (
    user_id         UUID PRIMARY KEY REFERENCES users(id),
    stands_level    SMALLINT NOT NULL DEFAULT 1 CHECK (stands_level BETWEEN 1 AND 5),
    pitch_level     SMALLINT NOT NULL DEFAULT 1 CHECK (pitch_level BETWEEN 1 AND 5),
    lights_level    SMALLINT NOT NULL DEFAULT 1 CHECK (lights_level BETWEEN 1 AND 5),
    training_level  SMALLINT NOT NULL DEFAULT 1 CHECK (training_level BETWEEN 1 AND 5),
    equipped_kit    VARCHAR(32) NOT NULL DEFAULT 'default_blue',
    equipped_ball   VARCHAR(32) NOT NULL DEFAULT 'classic_white'
);
```

---

## ۷. لایه انتزاعی در کلاینت Godot (`EconomyGateway`)

برای اینکه رابط کاربری (`MainMenu`، `Upgrade Lab`، `Marketplace`، `Stadium`) بدون تغییر کد بتواند هم با حالت آفلاین و هم با سرور واقعی کار کند، یک کلاس پایه `EconomyGateway` تعریف می‌شود:

```gdscript
class_name EconomyGateway
extends Node

# هر دو پیاده‌سازی (LocalEconomyGateway و ServerEconomyGateway) این متدها را ارائه می‌دهند:
func fetch_roster() -> Array: return []
func upgrade_player_stat(player_id: String, stat_key: String) -> Dictionary: return {}
func update_player_appearance(player_id: String, dna: Dictionary) -> Dictionary: return {}
func list_player_on_market(player_id: String, price: int) -> Dictionary: return {}
func buy_market_listing(listing_id: String) -> Dictionary: return {}
func upgrade_facility(facility_key: String) -> Dictionary: return {}
```

- در **حالت آفلاین**: `LocalEconomyGateway` مستقیماً به `ProfileManager` (`user://saves/profiles.json`) وصل است.
- در **حالت آنلاین**: `ServerEconomyGateway` با `HTTPRequest` و هدر `Authorization: Bearer <JWT>` به سرویس Backend (FastAPI / Go / Nakama) متصل می‌شود و فقط پاسخ تأییدشده سرور را در UI نمایش می‌دهد.
