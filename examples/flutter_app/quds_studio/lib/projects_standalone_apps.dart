/// Complete Multi-Screen Standalone Mobile Applications written 100% in Quds
/// across modular folders (`screens/`, `data/`, `ui/`, `assets/`) and executed
/// live by the embedded Quds interpreter (`viz.app`, `viz.route`, `viz.navigate`,
/// `viz.event`, `quds:audio`, `quds:assets`).
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quds/interpreter.dart';

import 'project_templates.dart';

// ---------------------------------------------------------------------------
// Procedural Binary BMP Product & App Icons
// ---------------------------------------------------------------------------

Uint8List _buildLaptopBmp() {
  const w = 32;
  const h = 24;
  final rows = List.generate(h, (y) {
    return List.generate(w, (x) {
      if (y >= 4 && y <= 16 && x >= 5 && x <= 26) {
        if (x == 5 || x == 26 || y == 4 || y == 16) return [148, 163, 184];
        return [14, 165, 233];
      }
      if (y >= 17 && y <= 19 && x >= 2 && x <= 29) return [203, 213, 225];
      return [15, 23, 42];
    });
  });
  return encodeQudsBmp24(rows, scale: 3);
}

Uint8List _buildHeadphonesBmp() {
  const w = 32;
  const h = 24;
  final rows = List.generate(h, (y) {
    return List.generate(w, (x) {
      final dx = x - 16.0;
      final dy = y - 13.0;
      final r2 = dx * dx + dy * dy;
      if (y <= 14 && r2 >= 56 && r2 <= 96) return [168, 85, 247];
      if (y >= 11 && y <= 19 && ((x >= 6 && x <= 10) || (x >= 21 && x <= 25))) {
        return [236, 72, 153];
      }
      return [15, 23, 42];
    });
  });
  return encodeQudsBmp24(rows, scale: 3);
}

Uint8List _buildSmartWatchBmp() {
  const w = 32;
  const h = 24;
  final rows = List.generate(h, (y) {
    return List.generate(w, (x) {
      if (x >= 13 && x <= 18 && (y <= 6 || y >= 17)) return [71, 85, 105];
      if (x >= 10 && x <= 21 && y >= 6 && y <= 17) {
        if (x == 10 || x == 21 || y == 6 || y == 17) return [245, 158, 11];
        if (y == 11 && x >= 12 && x <= 19) return [16, 185, 129];
        return [6, 11, 24];
      }
      return [15, 23, 42];
    });
  });
  return encodeQudsBmp24(rows, scale: 3);
}

Uint8List _buildDroneBmp() {
  const w = 32;
  const h = 24;
  final rows = List.generate(h, (y) {
    return List.generate(w, (x) {
      if (y == 12 && x >= 6 && x <= 25) return [148, 163, 184];
      if (y >= 10 && y <= 14 && x >= 12 && x <= 19) return [56, 189, 248];
      if (y >= 8 && y <= 9 && ((x >= 4 && x <= 9) || (x >= 22 && x <= 27))) {
        return [250, 204, 21];
      }
      return [15, 23, 42];
    });
  });
  return encodeQudsBmp24(rows, scale: 3);
}

Uint8List _buildClinicBannerBmp() {
  const w = 32;
  const h = 24;
  final rows = List.generate(h, (y) {
    return List.generate(w, (x) {
      if (x == 0 || y == 0 || x == w - 1 || y == h - 1) return [16, 185, 129];
      if ((x >= 14 && x <= 17 && y >= 6 && y <= 17) ||
          (y >= 10 && y <= 13 && x >= 10 && x <= 21)) {
        return [244, 63, 94];
      }
      return [12, 22, 38];
    });
  });
  return encodeQudsBmp24(rows, scale: 3);
}

const String _sharedUiKitQuds =
    '''# Reusable declarative UI item builders for Quds multi-screen apps
statItem(title: String, val: String, col: String) -> Map:
    return map:
        "label": title
        "value": val
        "color": col

tabItem(id: String, title: String, icon: String, badge: int) -> Map:
    return map:
        "id": id
        "label": title
        "icon": icon
        "badge": badge

rowBtn(id: String, title: String, style: String, navTo: String) -> Map:
    return map:
        "id": id
        "label": title
        "style": style
        "navTo": navTo
''';

// ---------------------------------------------------------------------------
// 1. Quds Smart Store — Complete 8-Screen E-Commerce App (100% Quds!)
//    Screens: home, catalog, product, cart, checkout, receipt, orders, settings
// ---------------------------------------------------------------------------

QudsWorkspace buildQudsSmartStoreAppWorkspace() {
  final ws = QudsWorkspace(
    name: 'quds_smart_store_app',
    entryPoint: 'main.quds',
    files: {
      'ui/kit.quds': _sharedUiKitQuds,
      'assets/products.json': '''[
  {"id": "p1", "name": "حاسوب QudsBook Pro 16", "category": "حواسيب", "price": 1490, "stock": 8, "rating": "4.9", "image": "assets/laptop.bmp", "desc": "معالج 12 نواة · ذاكرة 32GB · شاشة OLED 120Hz مثالي للمطورين"},
  {"id": "p2", "name": "سماعة Pulse ANC Pro", "category": "صوتيات", "price": 240, "stock": 19, "rating": "4.8", "image": "assets/headphones.bmp", "desc": "عزل ضوضاء نشط 48dB · صوت مكاني محيطي · بطارية 45 ساعة"},
  {"id": "p3", "name": "ساعة QudsFit Titanium", "category": "أجهزة ذكية", "price": 360, "stock": 12, "rating": "4.9", "image": "assets/watch.bmp", "desc": "مستشعر تخطيط قلب ECG فوري · GPS مزدوج · مقاومة للماء 100m"},
  {"id": "p4", "name": "درون SkyCam 4K AI", "category": "تصوير", "price": 780, "stock": 5, "rating": "4.7", "image": "assets/drone.bmp", "desc": "تتبع ذكي للأهداف · تصوير 4K 60fps · زمن طيران 38 دقيقة"}
]
''',
      'data/store_repo.quds':
          '''# Helper functions for product lookup & cart calculations
findProduct(products: List, pid: String) -> Object:
    var i = 0
    while i < products.length:
        item = products[i]
        if item["id"] == pid:
            return item
        i = i + 1
    return products[0]

cartTotalItems(cartIds: List, cartQtys: List) -> int:
    var total = 0
    var i = 0
    while i < cartQtys.length:
        total = total + cartQtys[i]
        i = i + 1
    return total

cartSubtotal(products: List, cartIds: List, cartQtys: List) -> int:
    var sum = 0
    var i = 0
    while i < cartIds.length:
        prod = findProduct(products, cartIds[i])
        sum = sum + (prod["price"] * cartQtys[i])
        i = i + 1
    return sum
''',
      'screens/home_screen.quds': '''# Screen 1: Home Dashboard
use ^.ui.kit as ui

renderHome(app: Object, products: List, cartCount: int, ordersCount: int, vipMode: bool) -> int:
    var heroBadge = "تطبيق متكامل يعمل 100% بمفسّر قدس"
    if vipMode:
        heroBadge = "عضوية VIP مفعّلة — خصم 10% تلقائي ⭐"
    app.hero(
        "أهلاً بك في متجر قدس الذكي",
        "تنقّل بين 8 شاشات كاملة: الرئيسية · المتجر · تفاصيل المنتج · السلة · الدفع · الفاتورة · الطلبات · الإعدادات",
        badge: heroBadge,
        color: "#10B981",
        imageAsset: "assets/laptop.bmp",
        actionId: "go_catalog",
        actionLabel: "تصفّح المنتجات الآن 🛍️",
        navTo: "catalog"
    )
    app.stats([
        ui.statItem("المنتجات المتاحة", products.length.toString(), "#38BDF8"),
        ui.statItem("في السلة", cartCount.toString(), "#F59E0B"),
        ui.statItem("الطلبات المكتملة", ordersCount.toString(), "#10B981")
    ])
    app.section("الأكثر طلباً اليوم 🔥", subtitle: "اضغط على أي منتج للانتقال إلى شاشة التفاصيل")
    var i = 0
    while i < 2:
        p = products[i]
        app.card(
            "home_" + p["id"],
            p["name"],
            subtitle: p["desc"],
            trailing: "\$" + p["price"].toString(),
            badge: "⭐ " + p["rating"] + " · " + p["category"],
            color: "#10B981",
            imageAsset: p["image"],
            navTo: "product",
            navParam: p["id"],
            actionId: "add:" + p["id"],
            actionLabel: "+ أضف للسلة"
        )
        i = i + 1
    app.rowButtons([
        ui.rowBtn("quick_cart", "🛒 فتح السلة (" + cartCount.toString() + ")", "primary", "cart"),
        ui.rowBtn("quick_orders", "📦 سجل الطلبات", "tonal", "orders")
    ])
    return 0
''',
      'screens/catalog_screen.quds': '''# Screen 2: Filterable Product Catalog
renderCatalog(app: Object, products: List, selectedCat: String) -> int:
    app.section("كتالوج المنتجات 🛍️", subtitle: "اختر التصنيف أو اضغط على أي بطاقة لعرض شاشة تفاصيل المنتج")
    app.chips("cat_filter", ["الكل", "حواسيب", "صوتيات", "أجهزة ذكية", "تصوير"], selected: selectedCat)
    var shown = 0
    var i = 0
    while i < products.length:
        p = products[i]
        if selectedCat == "الكل" or p["category"] == selectedCat:
            shown = shown + 1
            app.card(
                "cat_" + p["id"],
                p["name"],
                subtitle: p["desc"],
                trailing: "\$" + p["price"].toString(),
                badge: p["category"] + " · متوفر " + p["stock"].toString(),
                color: "#38BDF8",
                imageAsset: p["image"],
                navTo: "product",
                navParam: p["id"],
                actionId: "add:" + p["id"],
                actionLabel: "+ أضف للسلة"
            )
        i = i + 1
    if shown == 0:
        app.alert("لا توجد منتجات في هذا التصنيف حالياً.", tone: "info")
    return 0
''',
      'screens/product_detail_screen.quds':
          '''# Screen 3: Product Details Screen (reached via deep navigation)
use ^.ui.kit as ui

renderProductDetail(app: Object, prod: Object, inCartQty: int) -> int:
    app.hero(
        prod["name"],
        prod["desc"],
        badge: "⭐ تقييم " + prod["rating"] + " · " + prod["category"],
        color: "#6366F1",
        imageAsset: prod["image"]
    )
    app.stats([
        ui.statItem("السعر", "\$" + prod["price"].toString(), "#10B981"),
        ui.statItem("المخزون المتاح", prod["stock"].toString() + " قطعة", "#38BDF8"),
        ui.statItem("الكمية بسلتك", inCartQty.toString(), "#F59E0B")
    ])
    stockRatio = prod["stock"] / 20.0
    app.progress("توفر المنتج في المستودع", stockRatio, trailing: prod["stock"].toString() + "/20", color: "#10B981")
    app.button("add:" + prod["id"], "🛒 إضافة إلى السلة (+\$" + prod["price"].toString() + ")", style: "primary")
    app.rowButtons([
        ui.rowBtn("goto_cart_now", "الانتقال إلى السلة", "primary", "cart"),
        ui.rowBtn("back_to_catalog", "متابعة التسوّق", "tonal", "catalog")
    ])
    return 0
''',
      'screens/cart_checkout_screen.quds':
          '''# Screens 4, 5 & 6: Cart, Checkout & Receipt
use ^.data.store_repo as repo
use ^.ui.kit as ui

renderCart(app: Object, products: List, cartIds: List, cartQtys: List, promoCode: String, vipMode: bool) -> int:
    app.section("سلة المشتريات 🛒", subtitle: "تحكّم بالكميات وأدخل كود الخصم QUDS20 للحصول على خصم 20%")
    if cartIds.length == 0:
        app.alert("السلة فارغة حالياً — أضف منتجات من المتجر للبدء.", tone: "info")
        app.button("browse_from_cart", "🛍️ تصفّح المنتجات", style: "primary", navTo: "catalog")
        return 0

    var i = 0
    while i < cartIds.length:
        pid = cartIds[i]
        qty = cartQtys[i]
        prod = repo.findProduct(products, pid)
        lineTotal = prod["price"] * qty
        app.card(
            "cart_item_" + pid,
            prod["name"],
            subtitle: "الكمية: " + qty.toString() + " × \$" + prod["price"].toString(),
            trailing: "\$" + lineTotal.toString(),
            imageAsset: prod["image"],
            color: "#F59E0B",
            navTo: "product",
            navParam: pid
        )
        app.rowButtons([
            ui.rowBtn("inc:" + pid, "+ زيادة", "primary", ""),
            ui.rowBtn("dec:" + pid, "- إنقاص", "tonal", ""),
            ui.rowBtn("rm:" + pid, "🗑️ حذف", "danger", "")
        ])
        i = i + 1

    app.divider()
    app.input("promo_input", "كود الخصم (جرّب QUDS20)", value: promoCode, placeholder: "QUDS20")
    sub = repo.cartSubtotal(products, cartIds, cartQtys)
    var disc = 0
    if promoCode == "QUDS20":
        disc = (sub * 20) ~/ 100
        app.alert("✅ تم تطبيق كود الخصم QUDS20 (-20%)!", tone: "success")
    if vipMode:
        disc = disc + ((sub * 10) ~/ 100)
    finalTotal = sub - disc
    app.stats([
        ui.statItem("المجموع الفرعي", "\$" + sub.toString(), "#94A3B8"),
        ui.statItem("الخصم", "-\$" + disc.toString(), "#10B981"),
        ui.statItem("الإجمالي النهائي", "\$" + finalTotal.toString(), "#38BDF8")
    ])
    app.button("proceed_checkout", "💳 المتابعة لإتمام الدفع (\$" + finalTotal.toString() + ")", style: "primary", navTo: "checkout")
    return 0

renderCheckout(app: Object, customerName: String, expressShip: bool, payMethod: String, finalTotal: int) -> int:
    app.section("إتمام الطلب والدفع 💳", subtitle: "املأ بيانات التوصيل وأكّد طلبك لإصدار الفاتورة الفورية")
    app.input("cust_name", "اسم العميل", value: customerName, placeholder: "أحمد محمد")
    app.toggle("express_ship", "توصيل سريع خلال ساعتين (+\$15)", value: expressShip, subtitle: "شحن مبرد ومؤمّن بالكامل")
    app.section("طريقة الدفع")
    app.chips("pay_method", ["بطاقة ائتمان", "Apple / Google Pay", "الدفع عند الاستلام"], selected: payMethod)
    var shipCost = 0
    if expressShip:
        shipCost = 15
    grand = finalTotal + shipCost
    app.stats([
        ui.statItem("قيمة الطلب", "\$" + finalTotal.toString(), "#38BDF8"),
        ui.statItem("التوصيل", "\$" + shipCost.toString(), "#F59E0B"),
        ui.statItem("المبلغ المطلوب", "\$" + grand.toString(), "#10B981")
    ])
    app.button("confirm_order", "✅ تأكيد الطلب ودفع \$" + grand.toString(), style: "primary")
    return 0

renderReceipt(app: Object, orderId: String, customerName: String, grandTotal: int, payMethod: String) -> int:
    app.hero(
        "تم تأكيد طلبك بنجاح! 🎉",
        "رقم الطلب: " + orderId + " · العميل: " + customerName,
        badge: "فاتورة إلكترونية معتمدة ✅",
        color: "#10B981"
    )
    app.alert("شكراً لتسوّقك معنا! يمكنك متابعة حالة الطلب من شاشة الطلبات.", tone: "success")
    app.stats([
        ui.statItem("رقم الفاتورة", orderId, "#38BDF8"),
        ui.statItem("المبلغ المدفوع", "\$" + grandTotal.toString(), "#10B981"),
        ui.statItem("وسيلة الدفع", payMethod, "#A855F7")
    ])
    app.button("go_orders_after", "📦 عرض سجل الطلبات", style: "primary", navTo: "orders")
    app.button("go_home_after", "🏠 العودة للرئيسية", style: "tonal", navTo: "home")
    return 0
''',
      'screens/orders_settings_screen.quds':
          '''# Screens 7 & 8: Orders History & App Settings
renderOrders(app: Object, orderIds: List, orderTotals: List, orderNames: List) -> int:
    app.section("سجل الطلبات 📦", subtitle: "جميع الطلبات المنفّذة خلال جلستك الحالية")
    if orderIds.length == 0:
        app.alert("لم تقم بأي طلب بعد — أضف منتجاً للسلة وأكمل الدفع!", tone: "info")
        app.button("orders_shop_btn", "🛍️ ابدأ التسوّق الآن", style: "primary", navTo: "catalog")
        return 0
    var i = orderIds.length - 1
    while i >= 0:
        app.card(
            "ord_" + orderIds[i],
            "طلب #" + orderIds[i],
            subtitle: "العميل: " + orderNames[i] + " · تم الدفع والتجهيز",
            trailing: "\$" + orderTotals[i].toString(),
            badge: "✅ مكتمل",
            color: "#10B981"
        )
        i = i - 1
    return 0

renderSettings(app: Object, vipMode: bool, sfxOn: bool) -> int:
    app.section("إعدادات التطبيق ⚙️", subtitle: "تحكّم بسلوك المتجر والمؤثرات الصوتية البرمجية")
    app.toggle("vip_toggle", "تفعيل عضوية VIP (خصم 10% تلقائي)", value: vipMode, subtitle: "ينعكس فوراً في الصفحة الرئيسية والسلة")
    app.toggle("sfx_toggle", "المؤثرات الصوتية داخل التطبيق 🔊", value: sfxOn, subtitle: "أصوات النقر وإضافة السلة وتأكيد الدفع عبر flutter_soloud")
    app.divider()
    app.button("test_sound_btn", "🔔 اختبار صوت تأكيد الدفع", style: "tonal")
    app.button("reset_store_btn", "🗑️ تصفير السلة والطلبات", style: "danger")
    return 0
''',
      'main.quds':
          '''# تطبيق متجر قدس الذكي المتكامل (8 شاشات حقيقية يديرها مفسّر قدس)
use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use ui.kit as ui
use data.store_repo as repo
use screens.home_screen as homeScr
use screens.catalog_screen as catScr
use screens.product_detail_screen as prodScr
use screens.cart_checkout_screen as cartScr
use screens.orders_settings_screen as ordScr

products = assets.readJson("assets/products.json")
var route = viz.route("home")
var param = viz.routeParam()
evt = viz.event()

# Persistent application state across screen transitions
var lastSeq = viz.state("lastSeq", 0)
var cartIds = viz.state("cartIds", ["p2"])
var cartQtys = viz.state("cartQtys", [1])
var selectedCat = viz.state("selectedCat", "الكل")
var promoCode = viz.state("promoCode", "")
var customerName = viz.state("customerName", "محمد أسعد")
var expressShip = viz.state("expressShip", false)
var payMethod = viz.state("payMethod", "بطاقة ائتمان")
var vipMode = viz.state("vipMode", false)
var sfxOn = viz.state("sfxOn", true)
var orderIds = viz.state("orderIds", [])
var orderTotals = viz.state("orderTotals", [])
var orderNames = viz.state("orderNames", [])
var lastOrderId = viz.state("lastOrderId", "")
var lastOrderTotal = viz.state("lastOrderTotal", 0)

# Process fresh UI events from any screen
if evt.seq > lastSeq:
    lastSeq = evt.seq
    eid = evt.id
    act = evt.action

    if act == "tab" or act == "back" or act == "card_tap":
        if sfxOn:
            audio.sfx("click", volume: 0.45)

    if eid == "cat_filter":
        selectedCat = evt.value
        if sfxOn:
            audio.sfx("click", volume: 0.45)

    if eid == "pay_method":
        payMethod = evt.value
        if sfxOn:
            audio.sfx("click", volume: 0.45)

    if eid == "promo_input":
        promoCode = evt.value
        if promoCode == "QUDS20" and sfxOn:
            audio.sfx("coin", volume: 0.65)

    if eid == "cust_name":
        customerName = evt.value

    if eid == "express_ship":
        expressShip = evt.value
        if sfxOn:
            audio.sfx("click", volume: 0.45)

    if eid == "vip_toggle":
        vipMode = evt.value
        if sfxOn:
            audio.sfx("coin", volume: 0.6)

    if eid == "sfx_toggle":
        sfxOn = evt.value
        if sfxOn:
            audio.sfx("success", volume: 0.6)

    if eid == "test_sound_btn":
        audio.sfx("levelup", volume: 0.75)

    if eid == "reset_store_btn":
        cartIds = []
        cartQtys = []
        orderIds = []
        orderTotals = []
        orderNames = []
        promoCode = ""
        if sfxOn:
            audio.sfx("alarm", volume: 0.5)

    # Add / Increment / Decrement / Remove cart item actions
    if eid.startsWith("add:") or eid.startsWith("inc:"):
        pid = eid.substring(4)
        var found = false
        var idx = 0
        while idx < cartIds.length:
            if cartIds[idx] == pid:
                cartQtys[idx] = cartQtys[idx] + 1
                found = true
            idx = idx + 1
        if not found:
            cartIds.add(pid)
            cartQtys.add(1)
        if sfxOn:
            audio.sfx("coin", volume: 0.65)

    if eid.startsWith("dec:"):
        pid = eid.substring(4)
        var nIds = []
        var nQtys = []
        var di = 0
        while di < cartIds.length:
            if cartIds[di] == pid:
                if cartQtys[di] > 1:
                    nIds.add(cartIds[di])
                    nQtys.add(cartQtys[di] - 1)
            else:
                nIds.add(cartIds[di])
                nQtys.add(cartQtys[di])
            di = di + 1
        cartIds = nIds
        cartQtys = nQtys
        if sfxOn:
            audio.sfx("click", volume: 0.45)

    if eid.startsWith("rm:"):
        pid = eid.substring(3)
        var rIds = []
        var rQtys = []
        var ri = 0
        while ri < cartIds.length:
            if cartIds[ri] != pid:
                rIds.add(cartIds[ri])
                rQtys.add(cartQtys[ri])
            ri = ri + 1
        cartIds = rIds
        cartQtys = rQtys
        if sfxOn:
            audio.sfx("click", volume: 0.45)

    # Confirm Order -> Compute total -> Push Order -> Navigate to Receipt Screen!
    if eid == "confirm_order" and cartIds.length > 0:
        sub = repo.cartSubtotal(products, cartIds, cartQtys)
        var disc = 0
        if promoCode == "QUDS20":
            disc = (sub * 20) ~/ 100
        if vipMode:
            disc = disc + ((sub * 10) ~/ 100)
        var shipCost = 0
        if expressShip:
            shipCost = 15
        grand = sub - disc + shipCost
        newOrdId = "QDS-" + (1001 + orderIds.length).toString()
        orderIds.add(newOrdId)
        orderTotals.add(grand)
        orderNames.add(customerName)
        lastOrderId = newOrdId
        lastOrderTotal = grand
        cartIds = []
        cartQtys = []
        promoCode = ""
        if sfxOn:
            audio.sfx("success", volume: 0.8)
        route = viz.navigate("receipt", param: newOrdId, clearStack: true)

# Save updated state
viz.setState("lastSeq", lastSeq)
viz.setState("cartIds", cartIds)
viz.setState("cartQtys", cartQtys)
viz.setState("selectedCat", selectedCat)
viz.setState("promoCode", promoCode)
viz.setState("customerName", customerName)
viz.setState("expressShip", expressShip)
viz.setState("payMethod", payMethod)
viz.setState("vipMode", vipMode)
viz.setState("sfxOn", sfxOn)
viz.setState("orderIds", orderIds)
viz.setState("orderTotals", orderTotals)
viz.setState("orderNames", orderNames)
viz.setState("lastOrderId", lastOrderId)
viz.setState("lastOrderTotal", lastOrderTotal)

cartCount = repo.cartTotalItems(cartIds, cartQtys)

# Compute current screen title
var screenTitle = "متجر قدس الذكي"
if route == "catalog":
    screenTitle = "كتالوج المنتجات"
if route == "product":
    screenTitle = "تفاصيل المنتج"
if route == "cart":
    screenTitle = "سلة المشتريات"
if route == "checkout":
    screenTitle = "إتمام الطلب والدفع"
if route == "receipt":
    screenTitle = "فاتورة الطلب"
if route == "orders":
    screenTitle = "سجل الطلبات"
if route == "settings":
    screenTitle = "إعدادات المتجر"

tabs = [
    ui.tabItem("home", "الرئيسية", "home", 0),
    ui.tabItem("catalog", "المتجر", "store", 0),
    ui.tabItem("cart", "السلة", "cart", cartCount),
    ui.tabItem("orders", "الطلبات", "receipt", 0),
    ui.tabItem("settings", "الإعدادات", "settings", 0)
]

app = viz.app(title: screenTitle, route: route, accent: "#10B981", tabs: tabs)

if route == "home":
    homeScr.renderHome(app, products, cartCount, orderIds.length, vipMode)
else:
    if route == "catalog":
        catScr.renderCatalog(app, products, selectedCat)
    else:
        if route == "product":
            targetId = param
            prod = repo.findProduct(products, targetId)
            var inQty = 0
            var qi = 0
            while qi < cartIds.length:
                if cartIds[qi] == prod["id"]:
                    inQty = cartQtys[qi]
                qi = qi + 1
            prodScr.renderProductDetail(app, prod, inQty)
        else:
            if route == "cart":
                cartScr.renderCart(app, products, cartIds, cartQtys, promoCode, vipMode)
            else:
                if route == "checkout":
                    sub2 = repo.cartSubtotal(products, cartIds, cartQtys)
                    var disc2 = 0
                    if promoCode == "QUDS20":
                        disc2 = (sub2 * 20) ~/ 100
                    if vipMode:
                        disc2 = disc2 + ((sub2 * 10) ~/ 100)
                    cartScr.renderCheckout(app, customerName, expressShip, payMethod, sub2 - disc2)
                else:
                    if route == "receipt":
                        cartScr.renderReceipt(app, lastOrderId, customerName, lastOrderTotal, payMethod)
                    else:
                        if route == "orders":
                            ordScr.renderOrders(app, orderIds, orderTotals, orderNames)
                        else:
                            ordScr.renderSettings(app, vipMode, sfxOn)

app.render()
''',
    },
  );
  ws.writeAssetBytes('assets/laptop.bmp', _buildLaptopBmp());
  ws.writeAssetBytes('assets/headphones.bmp', _buildHeadphonesBmp());
  ws.writeAssetBytes('assets/watch.bmp', _buildSmartWatchBmp());
  ws.writeAssetBytes('assets/drone.bmp', _buildDroneBmp());
  return ws;
}

// ---------------------------------------------------------------------------
// 2. Quds Smart Clinic — Complete 5-Screen Medical App (100% Quds!)
//    Screens: dashboard, doctors, booking, vitals, appointments
// ---------------------------------------------------------------------------

QudsWorkspace buildQudsSmartClinicAppWorkspace() {
  final ws = QudsWorkspace(
    name: 'quds_smart_clinic_app',
    entryPoint: 'main.quds',
    files: {
      'ui/kit.quds': _sharedUiKitQuds,
      'assets/doctors.json': '''[
  {"id": "d1", "name": "د. سارة المنصور", "spec": "قلب وأوعية", "fee": 65, "rating": "4.9", "slots": ["10:00 ص", "11:30 ص", "02:00 م"]},
  {"id": "d2", "name": "د. خالد العتيبي", "spec": "أعصاب", "fee": 80, "rating": "4.8", "slots": ["09:30 ص", "01:00 م", "04:30 م"]},
  {"id": "d3", "name": "د. ليلى حسن", "spec": "باطنية", "fee": 55, "rating": "4.9", "slots": ["10:30 ص", "12:00 م", "03:30 م"]}
]
''',
      'screens/clinic_views.quds':
          '''# All 5 Medical App Screens driven by Quds Interpreter
use ^.ui.kit as ui

findDoctor(doctors: List, did: String) -> Object:
    var i = 0
    while i < doctors.length:
        if doctors[i]["id"] == did:
            return doctors[i]
        i = i + 1
    return doctors[0]

renderDashboard(app: Object, apptCount: int, bpm: int, bmiText: String) -> int:
    app.hero(
        "عيادة قدس الذكية 🏥",
        "تطبيق طبي كامل متعدد الشاشات: الأطباء · حجز المواعيد · الفحص الحيوي · سجل المواعيد",
        badge: "تشخيص ومتابعة فورية",
        color: "#0EA5E9",
        imageAsset: "assets/clinic_banner.bmp",
        actionId: "dash_book",
        actionLabel: "احجز موعدك الآن 📅",
        navTo: "doctors"
    )
    app.stats([
        ui.statItem("مواعيدك القادمة", apptCount.toString(), "#10B981"),
        ui.statItem("معدل النبض", bpm.toString() + " BPM", "#F43F5E"),
        ui.statItem("مؤشر BMI", bmiText, "#38BDF8")
    ])
    app.section("الخدمات السريعة")
    app.card(
        "srv_doctors",
        "الأطباء المتخصصون 🩺",
        subtitle: "استعرض الأطباء والتخصصات واختر الموعد المناسب",
        badge: "3 عيادات متاحة",
        color: "#0EA5E9",
        navTo: "doctors"
    )
    app.card(
        "srv_vitals",
        "الفحص الحيوي والنبض ❤️",
        subtitle: "احسب مؤشر الكتلة BMI واختبر صوت نبض القلب المباشر",
        badge: "تفاعلي + صوت",
        color: "#F43F5E",
        navTo: "vitals"
    )
    return 0

renderDoctors(app: Object, doctors: List, specFilter: String) -> int:
    app.section("اختر الطبيب 🩺", subtitle: "اضغط على أي طبيب للانتقال إلى شاشة حجز الموعد")
    app.chips("spec_filter", ["الكل", "قلب وأوعية", "أعصاب", "باطنية"], selected: specFilter)
    var i = 0
    while i < doctors.length:
        d = doctors[i]
        if specFilter == "الكل" or d["spec"] == specFilter:
            app.card(
                "doc_" + d["id"],
                d["name"],
                subtitle: "التخصص: " + d["spec"] + " · ⭐ " + d["rating"],
                trailing: "\$" + d["fee"].toString(),
                badge: "متاح اليوم",
                color: "#0EA5E9",
                navTo: "booking",
                navParam: d["id"]
            )
        i = i + 1
    return 0

renderBooking(app: Object, doc: Object, selectedSlot: String, patientNote: String) -> int:
    app.hero(
        doc["name"],
        "التخصص: " + doc["spec"] + " · رسوم الكشف: \$" + doc["fee"].toString(),
        badge: "شاشة حجز موعد 📅",
        color: "#10B981"
    )
    app.section("اختر الوقت المناسب")
    app.chips("slot_pick", doc["slots"], selected: selectedSlot)
    app.input("patient_note", "ملاحظات أو أعراض للمراجعة", value: patientNote, placeholder: "فحص دوري عام...")
    app.button("confirm_booking", "✅ تأكيد حجز الموعد (" + selectedSlot + ")", style: "primary")
    return 0

renderVitals(app: Object, weightKg: int, heightCm: int, bpm: int) -> int:
    hM = heightCm / 100.0
    bmi = weightKg / (hM * hM)
    bmiRounded = (bmi * 10.0).round() / 10.0
    var status = "وزن مثالي ✅"
    var tone = "success"
    if bmi >= 25.0:
        status = "زيادة وزن خفيفة ⚠️"
        tone = "warning"
    if bmi < 18.5:
        status = "نقص وزن ⚠️"
        tone = "warning"
    app.section("الفحص الحيوي والنبض ❤️", subtitle: "عدّل القيم واختبر نغمة مراقب القلب الطبية")
    app.alert("مؤشر كتلة الجسم BMI = " + bmiRounded.toString() + " — " + status, tone: tone)
    app.stats([
        ui.statItem("الوزن", weightKg.toString() + " kg", "#38BDF8"),
        ui.statItem("الطول", heightCm.toString() + " cm", "#A855F7"),
        ui.statItem("النبض", bpm.toString() + " BPM", "#F43F5E")
    ])
    app.rowButtons([
        ui.rowBtn("w_plus", "+2 كغ وزن", "tonal", ""),
        ui.rowBtn("w_minus", "-2 كغ وزن", "tonal", ""),
        ui.rowBtn("bpm_plus", "+10 نبض", "primary", ""),
        ui.rowBtn("bpm_minus", "-10 نبض", "tonal", "")
    ])
    app.button("pulse_beep_btn", "💓 سماع نبضة مراقب القلب (ECG Beep)", style: "primary")
    return 0

renderAppointments(app: Object, apptDocs: List, apptSlots: List, apptNotes: List) -> int:
    app.section("مواعيدي المحجوزة 📅", subtitle: "إدارة جميع حجوزاتك الطبية")
    if apptDocs.length == 0:
        app.alert("لا توجد مواعيد محجوزة حالياً.", tone: "info")
        app.button("book_first_btn", "🩺 احجز موعدك الأول", style: "primary", navTo: "doctors")
        return 0
    var i = apptDocs.length - 1
    while i >= 0:
        app.card(
            "ap_" + i.toString(),
            apptDocs[i],
            subtitle: "الموعد: " + apptSlots[i] + " · " + apptNotes[i],
            badge: "مؤكّد ✅",
            color: "#10B981",
            actionId: "cancel_ap:" + i.toString(),
            actionLabel: "إلغاء الموعد"
        )
        i = i - 1
    return 0
''',
      'main.quds':
          '''# تطبيق العيادة الذكية (5 شاشات تفاعلية يديرها مفسّر قدس + صوت طبي)
use quds:viz as viz
use quds:audio as audio
use quds:assets as assets
use ui.kit as ui
use screens.clinic_views as views

doctors = assets.readJson("assets/doctors.json")
var route = viz.route("dashboard")
var param = viz.routeParam()
evt = viz.event()

var lastSeq = viz.state("lastSeq", 0)
var specFilter = viz.state("specFilter", "الكل")
var selectedSlot = viz.state("selectedSlot", "10:00 ص")
var patientNote = viz.state("patientNote", "فحص دوري")
var weightKg = viz.state("weightKg", 74)
var heightCm = viz.state("heightCm", 176)
var bpm = viz.state("bpm", 72)
var apptDocs = viz.state("apptDocs", ["د. سارة المنصور"])
var apptSlots = viz.state("apptSlots", ["11:30 ص"])
var apptNotes = viz.state("apptNotes", ["متابعة تخطيط قلب"])

if evt.seq > lastSeq:
    lastSeq = evt.seq
    eid = evt.id
    act = evt.action

    if act == "tab" or act == "back" or act == "card_tap":
        audio.sfx("click", volume: 0.45)

    if eid == "spec_filter":
        specFilter = evt.value
        audio.sfx("click", volume: 0.4)

    if eid == "slot_pick":
        selectedSlot = evt.value
        audio.sfx("click", volume: 0.45)

    if eid == "patient_note":
        patientNote = evt.value

    if eid == "w_plus":
        weightKg = weightKg + 2
        audio.sfx("click", volume: 0.4)
    if eid == "w_minus" and weightKg > 40:
        weightKg = weightKg - 2
        audio.sfx("click", volume: 0.4)
    if eid == "bpm_plus" and bpm < 180:
        bpm = bpm + 10
        audio.sfx("heartbeat", volume: 0.65, pitch: bpm / 72.0)
    if eid == "bpm_minus" and bpm > 45:
        bpm = bpm - 10
        audio.sfx("heartbeat", volume: 0.65, pitch: bpm / 72.0)
    if eid == "pulse_beep_btn":
        audio.sfx("heartbeat", volume: 0.8, pitch: bpm / 72.0)

    if eid == "confirm_booking":
        doc = views.findDoctor(doctors, param)
        apptDocs.add(doc["name"])
        apptSlots.add(selectedSlot)
        apptNotes.add(patientNote)
        audio.sfx("success", volume: 0.75)
        route = viz.navigate("appointments", clearStack: true)

    if eid.startsWith("cancel_ap:"):
        var nDocs = []
        var nSlots = []
        var nNotes = []
        var ci = 0
        while ci < apptDocs.length:
            if "cancel_ap:" + ci.toString() != eid:
                nDocs.add(apptDocs[ci])
                nSlots.add(apptSlots[ci])
                nNotes.add(apptNotes[ci])
            ci = ci + 1
        apptDocs = nDocs
        apptSlots = nSlots
        apptNotes = nNotes
        audio.sfx("alarm", volume: 0.45)

viz.setState("lastSeq", lastSeq)
viz.setState("specFilter", specFilter)
viz.setState("selectedSlot", selectedSlot)
viz.setState("patientNote", patientNote)
viz.setState("weightKg", weightKg)
viz.setState("heightCm", heightCm)
viz.setState("bpm", bpm)
viz.setState("apptDocs", apptDocs)
viz.setState("apptSlots", apptSlots)
viz.setState("apptNotes", apptNotes)

hM = heightCm / 100.0
bmiStr = (((weightKg / (hM * hM)) * 10.0).round() / 10.0).toString()

var title = "عيادة قدس الذكية"
if route == "doctors":
    title = "الأطباء المتخصصون"
if route == "booking":
    title = "حجز موعد جديد"
if route == "vitals":
    title = "الفحص الحيوي"
if route == "appointments":
    title = "مواعيدي المحجوزة"

tabs = [
    ui.tabItem("dashboard", "الرئيسية", "home", 0),
    ui.tabItem("doctors", "الأطباء", "doctor", 0),
    ui.tabItem("vitals", "الفحص", "heart", 0),
    ui.tabItem("appointments", "مواعيدي", "calendar", apptDocs.length)
]

app = viz.app(title: title, route: route, accent: "#0EA5E9", tabs: tabs)

if route == "dashboard":
    views.renderDashboard(app, apptDocs.length, bpm, bmiStr)
else:
    if route == "doctors":
        views.renderDoctors(app, doctors, specFilter)
    else:
        if route == "booking":
            doc = views.findDoctor(doctors, param)
            views.renderBooking(app, doc, selectedSlot, patientNote)
        else:
            if route == "vitals":
                views.renderVitals(app, weightKg, heightCm, bpm)
            else:
                views.renderAppointments(app, apptDocs, apptSlots, apptNotes)

app.render()
''',
    },
  );
  ws.writeAssetBytes('assets/clinic_banner.bmp', _buildClinicBannerBmp());
  return ws;
}

final List<StudioProjectTemplate> standaloneMultiScreenAppTemplates = [
  StudioProjectTemplate(
    id: 'quds_smart_store_app',
    nameAr: 'تطبيق متجر قدس المتكامل (8 شاشات + صوت)',
    nameEn: 'Quds Smart Store App (8 Screens + Audio)',
    subtitleAr:
        'تطبيق حقيقي متعدد الشاشات: رئيسية · متجر · تفاصيل · سلة · دفع · فاتورة · طلبات',
    subtitleEn:
        'Full 8-screen interpreter-driven e-commerce app with cart, checkout & audio',
    icon: Icons.storefront_rounded,
    accentColor: const Color(0xFF10B981),
    builder: buildQudsSmartStoreAppWorkspace,
  ),
  StudioProjectTemplate(
    id: 'quds_smart_clinic_app',
    nameAr: 'تطبيق العيادة الذكية (5 شاشات + صوت طبي)',
    nameEn: 'Quds Smart Clinic App (5 Screens + Audio)',
    subtitleAr:
        'تطبيق طبي متعدد الشاشات: أطباء · حجز مواعيد · فحص BMI ونبض ECG',
    subtitleEn:
        '5-screen medical clinic app with doctor booking, BMI & ECG pulse audio',
    icon: Icons.medical_services_rounded,
    accentColor: const Color(0xFF0EA5E9),
    builder: buildQudsSmartClinicAppWorkspace,
  ),
];
