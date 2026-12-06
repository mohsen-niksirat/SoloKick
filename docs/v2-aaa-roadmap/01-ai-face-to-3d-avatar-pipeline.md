# SoloKick V2 — پایپ‌لاین هوش مصنوعی تبدیل عکس (تمام‌رخ + نیم‌رخ) به آواتار سه‌بعدی قابل بازی
*(AI Face-to-3D Footballer Avatar Pipeline — Engineering Blueprint)*

این سند معماری فنی سطح استودیو را برای تبدیل **۲ عکس ساده از کاربر (تمام‌رخ + نیم‌رخ)** به یک **آواتار سه‌بعدی سبک‌دار و قابل بازی** در **SoloKick (Godot 4.x Mobile)** تعریف می‌کند — بدون نیاز به ریگینگ دستی و با بودجه دقیق پرفورمنس موبایل.

---

## ۱. اصل معماری: اسکلت یکپارچه و ساختار ماژولار سر/بدن (Canonical Skeleton + Modular Head Socket)

بزرگ‌ترین اشتباه در بازی‌های موبایل این است که برای هر بازیکن یک مدل تمام‌قد جداگانه تولید و ریگ شود. راه‌حل استودیویی (مشابه EA FC، eFootball و NBA 2K) **جداسازی کامل سر (Head) از بدن (Body)** روی یک **اسکلت استاندارد واحد** است:

- **اسکلت استاندارد واحد (`Canonical Humanoid Skeleton — 26 Bones`)**:
  - `Root` -> `Hips` -> `Spine` -> `Spine1` -> `Spine2` -> `Neck` -> `Head`
  - بازوها: `Left/RightShoulder` -> `Arm` -> `ForeArm` -> `Hand` (۸ استخوان)
  - پاها: `Left/RightUpLeg` -> `Leg` -> `Foot` -> `ToeBase` (۸ استخوان)
  - سوکت‌های اضافی: `HairSocket` و `BeardSocket` روی استخوان `Head`
- **معماری ماژولار سر و بدن**:
  - **بدن (`Body_Base.glb`)**: مشترک بین تمام بازیکنان! لباس تیم (`Custom Kit Designer`)، قد (`height_scale`) و عرض شانه/بدن (`build_scale`) به صورت زنده روی همین اسکلت اعمال می‌شوند.
  - **سر تولیدشده (`user_{id}_head.glb`)**: فقط مش سر و گردن (متصل به استخوان `Head` و `Neck` با وزن‌دهی استاندارد) است که از طریق `BoneAttachment3D` یا `Skeleton3D` مشترک روی بدن سوار می‌شود.
  - **نتیجه**: تمام انیمیشن‌های فوتبال (`Idle`, `Walk`, `Run`, `Kick`, `Header`, `Tackle`, `Dive`, `Celebration`) با **صفر ساعت ریگینگ دستی** روی چهره هر کاربر اجرا می‌شوند!

---

## ۲. مقایسه و انتخاب موتور هوش مصنوعی بازسازی چهره (AI Reconstruction Pipeline)

دو رویکرد اصلی در صنعت وجود دارد:

| معیار | رویکرد A: **Parametric 3DMM Fitting** (FLAME + DECA / EMOCA / HRN + InsightFace) | رویکرد B: **Generative Image-to-3D** (Tripo3D / Meshy / InstantMesh) |
|---|---|---|
| **توپولوژی مش (Mesh Topology)** | **۱۰۰٪ یکسان و ثابت** (هر سر دقیقاً همان رئوس و UV را دارد!) | تصادفی و نامنظم (نیاز به Retopology و UV Unwrap خودکار) |
| **سازگاری با انیمیشن و مو/ریش** | **فوری و بدون خطا** (چشم‌ها، دهان و گردن همیشه سر جای دقیق هستند) | بسیار دشوار؛ نیاز به تراز دستی |
| **دقت شباهت به عکس تمام‌رخ + نیم‌رخ** | بسیار بالا (به‌ویژه با Multi-View FLAME Fitting برای بینی و فک در نیم‌رخ) | متوسط (معمولاً چهره را تغییر می‌دهد) |
| **هزینه و زمان اجرا روی GPU** | **۲ تا ۶ ثانیه** روی یک GPU اقتصادی (`T4 / L4`) — هزینه **< $0.003** به ازای هر آواتار! | ۲۰ تا ۶۰ ثانیه — هزینه $0.05 تا $0.20 به ازای هر آواتار |
| **پیشنهاد نهایی برای SoloKick** | **✅ انتخاب اصلی (Production Standard)** | فقط برای تولید اسکین‌های فانتزی خاص (آفلاین توسط تیم هنری) |

### جریان دقیق پایپ‌لاین پیشنهادی (FLAME 2-View Fitting):
1. **ورودی**: ۲ عکس (`front.jpg` تمام‌رخ + `side.jpg` نیم‌رخ ۹۰ درجه) ارسال‌شده از کلاینت موبایل.
2. **پیش‌پردازش و پالایش (`Moderation & Alignment`)**:
   - تشخیص چهره و ۶۸ نقطه کلیدی (`InsightFace / MediaPipe Face Mesh`) + بررسی کیفیت نور و زاویه.
   - فیلتر ایمنی محتوا (NSFW / Non-Face Rejection) قبل از ورود به صف GPU.
3. **بازسازی پارامتریک دو-نما (`2-View FLAME + HRN Fitting`)**:
   - استخراج بردار شکل چهره (`shape_betas`, 100 پارامتر) از هر دو نمای تمام‌رخ (عرض صورت، چشم‌ها، لب‌ها) و نیم‌رخ (برآمدگی بینی، پیشانی، خط فک و چانه).
   - سبک‌سازی خودکار (Stylization Pass): اعمال یک Blend-Shape سبک‌دار (`0.25–0.35`) تا چهره واقعی کاربر با استایل Stylized/Arcade بازی SoloKick هماهنگ شود (جلوگیری از Uncanny Valley!).
4. **پخت بافت پوست (`UV Texture Baking`)**:
   - نگاشت رنگ پوست و جزئیات چهره از عکس تمام‌رخ به نقشه UV استاندارد FLAME، حذف سایه‌های تند (Delighting) و هماهنگ‌سازی رنگ گردن با `skin_tone` بدن.
5. **بهینه‌سازی و خروجی موبایل (`Mobile GLB Export`)**:
   - Decimation کنترل‌شده با حفظ حلقه‌های چشم/دهان -> **حداکثر ۲٬۵۰۰ مثلث (`< 2.5K tris`)** برای سر.
   - بافت فشرده **`512x512` WebP/JPEG** با کانتینر `glTF Binary (.glb)` -> حجم نهایی **۴۰۰ تا ۸۰۰ کیلوبایت (`< 800 KB`)**.

---

## ۳. معماری بک‌اند غیرهمزمان و مقیاس‌پذیر (Async Backend & Cloud GPU)

تولید آواتار هرگز نباید روی سرور اصلی گیم یا API انجام شود؛ کاملاً **غیرهمزمان (Async Job Queue)** است:

```
[Godot Mobile Client]
   │ 1. POST /avatars/jobs (2 photos + JWT)
   ▼
[FastAPI Gateway] ──▶ [Moderation & Validation] ──▶ [Redis / Celery Queue]
   │ 2. Returns {job_id, status: "QUEUED"}                  │
   │                                                        ▼
   │                                          [Stateless GPU Worker (RunPod / Modal)]
   │                                          • FLAME 2-View Fitting + Stylization
   │                                          • 512x512 Delighting + UV Bake
   │                                          • Export < 800KB .glb (Draco/Meshopt)
   │                                                        │
   │ 3. Poll GET /avatars/jobs/{id}                         ▼
   │    (or WebSocket Push)                     [Cloudflare R2 / S3 + CDN]
   ▼                                            • Signed Immutable URL
[Godot Client Downloads .glb]                   • Auto-Delete Raw Photos (TTL = 5 min)
   • Cache locally in user://avatars/{id}.glb
   • Mount on Head BoneAttachment3D
```

### امنیت، حریم خصوصی و بودجه هزینه (Privacy, Cost & Latency)
- **حریم خصوصی (Zero Photo Retention)**: عکس‌های خام کاربر بلافاصله پس از اتمام Job (حداکثر ۵ دقیقه) از حافظه موقت پاک می‌شوند و **هرگز** در دیتابیس ذخیره نمی‌شوند؛ فقط فایل `.glb` سبک‌دار نهایی روی CDN می‌ماند.
- **زمان انتظار کاربر (Latency Budget)**: کل فرآیند از آپلود تا نمایش روی استند 3D Locker Room حدود **۵ تا ۱۰ ثانیه** (با انیمیشن اسکن سه‌بعدی در UI).
- **هزینه عملیاتی (Unit Economics)**: با GPU Serverless (مثل **Modal** یا **RunPod Serverless** با `NVIDIA L4` یا `T4`)، هر آواتار کمتر از **۰.۰۰۴ دلار** هزینه دارد (با ۱ دلار می‌توان ~۲۵۰ آواتار تولید کرد!).
- **محدودیت نرخ (Rate Limit)**: حداکثر ۳ ساخت آواتار رایگان در هفته برای هر اکانت + کش دائمی روی CDN و حافظه گوشی (`user://avatars/`).
