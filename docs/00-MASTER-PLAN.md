# SoloKick — Master Architecture & Roadmap

**SoloKick** یک بازی فوتبال ۵v۵ سه‌بعدی سبک‌دار (Stylized Low-Poly) ساخته‌شده با **Godot 4.7.2-stable (GLES3 / GL Compatibility)** برای موبایل (Android `arm64-v8a`) و دسکتاپ است.

## نقشه راه و فازها (Phases)

- **Phase 1 — Offline 5v5 MVP**: زمین ۵v۵، فیزیک توپ، کنترل بازیکن، هوش مصنوعی ۵v۵، دوربین‌های Broadcast/Behind-Player/Dynamic، شمارش معکوس ۳-۲-۱، تعویض زمین نیمه دوم.
- **Phase 2 — 5-Player Roster, Credits & Upgrades**: منوی اصلی، ۵ اسلات بازیکن، سیستم سکه و XP، آزمایشگاه ارتقای ۶ مهارت (`ProfileManager`).
- **Phase 3 — Online Multiplayer (ENet UDP + Bot Backfill)**: شبکه سرور-محور ENet UDP (پورت `7777`)، لابی آنلاین ۱۰ نفره، اسنپ‌شات ۲۵Hz، ورودی کلاینت ۳۰Hz، جایگزینی آنی بات هنگام قطع اتصال، و پشتیبانی از سرور اختصاصی (`--server`).
- **Phase 4 — Audio, Visual Polish & Player Appearance DNA**: افکت‌های صوتی رویه‌ای سبک (`AudioManager`)، استادیوم با نورافکن و سکو، مدل آناتومی گرد و انیمیشن‌دار بازیکنان، و سیستم DNA ظاهری (`PlayerAppearance`) با قابلیت اتصال به مدل‌های اختصاصی `.glb`.
- **Phase 5 — Meta Economy, Marketplace, Stadium & Anti-Crack Server Architecture**:
  - مستند کامل معماری اقتصاد سرور-محور، مارکت‌پلیس P2P با Escrow اتمیک، ارتقای استادیوم، فروشگاه تزئینی، طرحواره PostgreSQL، امنیت ضد-کرک (ضد Lucky Patcher / GameGuardian)، و لایه انتزاعی `EconomyGateway`:
  - [05-marketplace-stadium-and-server-economy.md](./05-marketplace-stadium-and-server-economy.md)
