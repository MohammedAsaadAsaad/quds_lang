# `quds_codepush_flutter`

Zero-fork **Flutter OTA (CodePush)** + **Server-Driven UI (`quds:ui`)** runtime powered by Ed25519-signed `.qbc` bytecode.

Works out of the box in **both Quds Flutter apps** (`quds create --f my_app --codepush`) and standard **Dart Flutter apps**.

## 3-Step Quick Start (Quds)

```sh
# 1. Create a Quds Flutter app pre-wired for CodePush (keys + quds.yaml + ota/app.quds + baseline.qbc)
quds create --f my_shop --codepush
cd my_shop

# 2. Develop with live Hot Reload
quds run -d chrome

# 3. Push an OTA update directly to users without store review!
quds push release --version 1.0.1 --rollout 10
```

## Minimal App Code (6 lines in Quds)

```quds
use package:flutter/material.dart
use package:quds_codepush_flutter/quds_codepush_flutter.dart

main():
  runApp:
    QudsCodePushApp.quick:
      appId: "my_shop"
      serverUrl: "https://ota.myshop.com"
      trustedPublicKey: "YOUR_ED25519_PUBLIC_KEY"
      baselineAsset: "assets/ota/baseline.qbc"
```

## Minimal OTA Screen (`ota/app.quds`)

```quds
use quds:ui as ui

render(data: Map) -> Map:
  qty = data["qty"] ?? 1
  return ui.page(
    title: "My Shop",
    body: ui.column(
      padding: 16,
      gap: 12,
      children: [
        ui.banner(title: "Flash Sale — 20% OFF", tone: "accent"),
        ui.card(
          title: "Annual Plan",
          subtitle: "Qty: {qty} — Total: {qty * 49}",
          trailing: ui.button(label: "+1", primary: true, onTap: "inc"),
        ),
      ],
    ),
  )

onAction(action: String, data: Map, payload: Map) -> Map:
  if action == "inc":
    data["qty"] = (data["qty"] ?? 1) + 1
  return data
```
