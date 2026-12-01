# أفق القدس 3D — Quds Horizon 3D (100% Pure `.quds` Project)

لعبة طيران ثلاثية الأبعاد مكتوبة **100% بلغة قدس (`.quds`)** — **صفر ملفات Dart داخل `lib/`!**
تعتمد اللعبة على حزمة المحرّك المستقلة [`packages/quds_game_flutter`](../../../packages/quds_game_flutter) (المفصولة نظيفاً عن حزمة [`packages/quds_codepush_flutter`](../../../packages/quds_codepush_flutter) المخصّصة للـ CodePush + SDUI).

## بنية المشروع (كل ملفات المصدر `.quds` فقط!)

```
quds_horizon_3d/
├── quds.yaml                      # تعريف حزمة قدس 1.2
├── lib/
│   └── main.quds                  # نقطة الدخول (تُترجم تلقائياً إلى lib/quds_gen/main.dart)
├── quds/
│   ├── baseline/                  # الإصدار الأصلي v1.0.0 (2 مراحل + واجهة quds:ui خالصة)
│   │   ├── main.quds
│   │   └── hud.quds
│   └── ota_releases/              # تحديثات CodePush تُوقّع بـ Ed25519 وتُحفَظ دائماً على القرص
│       ├── v1_1_0/                # العاصفة الشمسية (+المرحلتان 3 و4 + تيربو + كومبو + واجهة ذهبية)
│       ├── v1_2_0/                # النيون السيبراني (+المرحلة 5 + مدفع ليزر 3D + واجهة Cyberpunk)
│       └── v1_3_0_broken/         # تجربة الحظر المحلي والتراجع التلقائي Auto-Rollback
└── assets/
    ├── textures/                  # خامات 3D وKey Art مخصّصة
    └── sfx/                       # 8 مؤثرات صوتية وموسيقى قمرة قيادة
```

## الترجمة والبناء والتشغيل

```bash
# 1. ترجمة مشروع قدس تلقائياً (يُولّد lib/main.dart من lib/main.quds):
dart run ../../../bin/quds.dart build --package .

# 2. الاختبار والبناء لأندرويد:
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
```
