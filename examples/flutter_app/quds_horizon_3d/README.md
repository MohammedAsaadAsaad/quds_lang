# أفق القدس 3D — Quds Horizon 3D

لعبة طيران ثلاثية الأبعاد (3D Starfighter) مكتوبة بالكامل بملفات **قدس (`.quds`)** حقيقية ومُفسَّرة حياً، مع واجهة ديناميكية مبنية بـ **`quds:ui`** وخامات صور حقيقية (Textures)، وتجربة **محاكاة Quds CodePush OTA حيّة** تُضيف مراحل 3D جديدة وتُغيّر الواجهة والأسلحة في لحظتها بدون إعادة تشغيل التطبيق!

## البنية النظيفة للمطوّرين (Zero Embedded Quds in Dart!)

كل منطق اللعبة والواجهة مكتوب كملفات `.quds` أصلية ومُنظّمة داخل مجلد `quds/`، بينما يعمل Flutter (`lib/main.dart`) كغلاف تشغيل رقيق (Thin Runtime Shell) يربط `quds:engine3d` و`quds_codepush_flutter`:

```
quds_horizon_3d/
├── quds/
│   ├── baseline/                  # الإصدار الأصلي v1.0.0 (2 مراحل + واجهة quds:ui كلاسيكية)
│   │   ├── main.quds              # محرك اللعبة 3D (quds:engine3d + quds:physics + dart:math)
│   │   └── hud.quds               # واجهة HUD والأزرار عبر quds:ui
│   └── ota_releases/              # حزم CodePush تُجمّع وتُوقّع بـ Ed25519 إلى .qbc وتُدفع حياً
│       ├── v1_1_0/                # العاصفة الشمسية (+المرحلتان 3 و4 + تيربو + كومبو + واجهة ذهبية)
│       │   ├── main.quds
│       │   └── hud.quds
│       ├── v1_2_0/                # النيون السيبراني (+المرحلة 5 + مدفع ليزر 3D + واجهة Cyberpunk)
│       │   ├── main.quds
│       │   └── hud.quds
│       └── v1_3_0_broken/         # تجربة تحديث معطوب (Crash-Loop Blacklist + Instant Auto-Rollback)
│           ├── main.quds
│           └── hud.quds
├── assets/textures/               # خامات 3D مخصّصة (road_dawn, hull_jet, magma_lava, cyber_grid, hero_icon)
└── lib/
    ├── main.dart                  # غلاف Flutter رقيق (QudsGame3DCanvas + QudsSduiRenderer + CodePush Console)
    ├── codepush_simulator.dart    # محاكي سيرفر CodePush يقرأ ملفات .quds الحقيقية ويوقّع .qbc وDelta Patch
    ├── engine3d_widget.dart       # عارض 3D بسرعة 60 FPS مع UV Textures وظلال وإضاءة
    └── quds_texture_cache.dart    # ذاكرة تخزين مؤقت لخامات GPU
```

## التشغيل والاختبار

```bash
cd examples/flutter_app/quds_horizon_3d
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
```
