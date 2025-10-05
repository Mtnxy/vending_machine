// main.dart
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:qr_flutter/qr_flutter.dart'; // for QR generation

void main() {
  runApp(const VendingMachineApp());
}

// ---------------- Product model ----------------
class Product {
  final String name;
  final int price;
  int stock;
  final String imagePath;

  Product({
    required this.name,
    required this.price,
    required this.stock,
    required this.imagePath,
  });
}

// ---------------- App entry ----------------
class VendingMachineApp extends StatelessWidget {
  const VendingMachineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vending Machine',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, fontFamily: 'NotoSansThai'),
      home: const VendingMachinePage(),
    );
  }
}

// ---------------- Main Page ----------------
class VendingMachinePage extends StatefulWidget {
  const VendingMachinePage({super.key});

  @override
  State<VendingMachinePage> createState() => _VendingMachinePageState();
}

class _VendingMachinePageState extends State<VendingMachinePage> {
  // สินค้า (แก้ชื่อ/ราคา/รูปได้ตามต้องการ)
  final List<Product> products = [
    Product(name: "แมส", price: 55, stock: 5, imagePath: "assets/mask.png"),
    Product(name: "แชมพู", price: 30, stock: 3, imagePath: "assets/champoo.png"),
    Product(name: "ร่มพกพา", price: 90, stock: 2, imagePath: "assets/umbrella.jpg"),
    Product(name: "ผ้าอนามัย", price: 25, stock: 4, imagePath: "assets/pad.png"),
    Product(name: "ทิชชู่เปียก", price: 25, stock: 6, imagePath: "assets/wet.png"),
    Product(name: "ครีมอาบน้ำ", price: 40, stock: 8, imagePath: "assets/soap.png"),
    Product(name: "แปรงสีฟัน", price: 35, stock: 8, imagePath: "assets/tooth.png"),
    Product(name: "ยาสีฟัน", price: 40, stock: 8, imagePath: "assets/toothpaste.png"),
    Product(name: "พลาสเตอร์", price: 20, stock: 9, imagePath: "assets/plaster.png"),
    Product(name: "ยาดม", price: 24, stock: 10, imagePath: "assets/inhaler.jpg"),
    Product(name: "แอลกอฮอล์เจล", price: 30, stock: 7, imagePath: "assets/gel.jpg"),
    Product(name: "น้ำดื่ม", price: 15, stock: 9, imagePath: "assets/namthip.png"),
  ];

  // cart: เก็บ index ของ product -> qty
  final Map<int, int> cart = {};

  String statusMessage = "เลือกสินค้า";
  bool isPreparing = false;
  bool isFinished = false;
  bool isQRShowing = false;
  int lastPaid = 0;
  int lastChange = 0;

  Timer? qrTimer;

  // ---------------- Cart helpers ----------------
  int cartTotal() {
    int total = 0;
    cart.forEach((idx, qty) {
      total += products[idx].price * qty;
    });
    return total;
  }

  int cartCount() {
    int c = 0;
    cart.forEach((idx, qty) => c += qty);
    return c;
  }
// ---------------- Cart helpers ----------------
void toggleCartIndex(int index) {
  final p = products[index];
  if (p.stock <= 0) {
    setState(() => statusMessage = "สินค้าหมด: ${p.name}");
    return;
  }
  if (isPreparing) return;

  setState(() {
    if (cart.containsKey(index)) {
      cart.remove(index);
      statusMessage = "ยกเลิก ${p.name}";
    } else {
      cart[index] = 1; // เลือกครั้งเดียว
      statusMessage = "เลือก ${p.name}";
    }
  });
}

  void removeOneFromCartIndex(int index) {
    if (!cart.containsKey(index)) return;
    setState(() {
      final cur = cart[index]!;
      if (cur <= 1) {
        cart.remove(index);
        statusMessage = "ยกเลิก ${products[index].name}";
      } else {
        cart[index] = cur - 1;
        statusMessage = "ลด ${products[index].name} x${cart[index]}";
      }
    });
  }

  void removeAllFromCartIndex(int index) {
    if (!cart.containsKey(index)) return;
    setState(() {
      cart.remove(index);
      statusMessage = "เอาออก ${products[index].name}";
    });
  }

  void clearCart() {
    setState(() {
      cart.clear();
    });
  }

  // ---------------- Purchase flow ----------------
  void startPreparingFlowAfterPurchase(int paid, int change) {
    // เรียกเมื่อ user ยืนยันรับสินค้า (หลังกรอกเบอร์แล้ว)
    setState(() {
      isPreparing = true;
      isFinished = false;
      isQRShowing = false;
      lastPaid = paid;
      lastChange = change;
      statusMessage = "กำลังเตรียมสินค้า...";
    });

    // จำลองเวลาเตรียมสินค้า
    Timer(const Duration(seconds: 3), () {
      setState(() {
        isPreparing = false;
        isFinished = true;
        statusMessage = "เสร็จสิ้น - กรุณารับสินค้าที่ช่องด้านล่าง";
      });
    });
  }

  // ลดสต็อกตาม cart (เรียกเมื่อชำระเงินสำเร็จ)
  void decrementStockForCart() {
    cart.forEach((idx, qty) {
      products[idx].stock = (products[idx].stock - qty).clamp(0, 9999);
    });
  }

  // ---------------- Payment popup (cash) ----------------
  void openPaymentPopup() {
    if (cart.isEmpty) {
      setState(() => statusMessage = "กรุณาเลือกสินค้าอย่างน้อย 1 รายการ");
      return;
    }
    if (isPreparing) return;
    // ตรวจสต็อกก่อน
    for (final entry in cart.entries) {
      if (products[entry.key].stock < entry.value) {
        setState(() => statusMessage = "สต็อกไม่พอสำหรับ ${products[entry.key].name}");
        return;
      }
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PaymentPopup(
        totalPrice: cartTotal(),
        onSuccess: (paid, change) {
          // ลดสต็อกตาม cart
          setState(() {
            decrementStockForCart();
          });
          Navigator.pop(context); // ปิด popup จ่ายเงิน
          // หลังจ่ายแล้ว ให้ขึ้นหน้าใส่เบอร์ก่อนเริ่มเตรียม
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => RewardPhonePopup(
              onCollected: (phone) {
                // phone ถ้าอยากเก็บไว้ ทำที่นี่ (ตอนนี้แค่แสดง snackbar)
                if (phone.trim().isNotEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text("สะสมแต้มของเบอร์ $phone เรียบร้อย")));
                }
                // เริ่มเตรียมสินค้า
                startPreparingFlowAfterPurchase(paid, change);
                clearCart();
              },
              onSkip: () {
                // เริ่มเตรียมสินค้าเลย
                startPreparingFlowAfterPurchase(paid, change);
                clearCart();
              },
            ),
          );
        },
      ),
    );
  }

  // ---------------- QR payment ----------------
  void startQRPaymentFlow() {
  if (cart.isEmpty) {
    setState(() => statusMessage = "กรุณาเลือกสินค้าก่อน");
    return;
  }
  if (isPreparing) return;

  // ตรวจสต็อก
  for (final entry in cart.entries) {
    if (products[entry.key].stock < entry.value) {
      setState(() => statusMessage = "สต็อกไม่พอสำหรับ ${products[entry.key].name}");
      return;
    }
  }

  setState(() {
    isQRShowing = true;
    statusMessage = "กรุณาสแกนเพื่อชำระเงิน...";
  });

  // เก็บ cart ไว้ก่อนล้าง
  final Map<int, int> lastCart = Map.from(cart);
  final int totalPrice = cartTotal();

  qrTimer?.cancel();
  qrTimer = Timer(const Duration(seconds: 5), () {
    if (!isQRShowing) return;

    // ลดสต็อกตาม cart สำรอง
    setState(() {
      lastCart.forEach((idx, qty) {
        products[idx].stock = (products[idx].stock - qty).clamp(0, 9999);
      });
    });

    // แสดง popup สะสมแต้ม **ก่อนเริ่มเตรียมสินค้า**
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => RewardPhonePopup(
        onCollected: (phone) {
          if (phone.trim().isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text("สะสมแต้มของเบอร์ $phone เรียบร้อย")));
          }
          // เริ่มเตรียมสินค้า โดยใช้ totalPrice และ cart สำรอง
          startPreparingFlowAfterPurchase(totalPrice, 0);
          clearCart();
        },
        onSkip: () {
          startPreparingFlowAfterPurchase(totalPrice, 0);
          clearCart();
        },
      ),
    );
  });
}


  void cancelQRPayment() {
    qrTimer?.cancel();
    setState(() {
      isQRShowing = false;
      statusMessage = "เลือกสินค้า";
    });
  }

  // ---------------- Pickup detail (after finished) ----------------
  void openPurchaseDetailAndReset() {
    if (!isFinished) return;
     final lastCart = cart.entries.map((e) => {
    'product': products[e.key],
    'qty': e.value,
  }).toList();
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => PurchaseDetailPopup(
        paid: lastPaid,
        change: lastChange,
        products: lastCart,
        onClose: () {
          setState(() {
            isFinished = false;
            statusMessage = "เลือกสินค้า";
            lastPaid = 0;
            lastChange = 0;
          });
          Navigator.pop(context);
        },
      ),
    );
  }

  @override
  void dispose() {
    qrTimer?.cancel();
    super.dispose();
  }

  // ---------------- UI ----------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade900,
      body: Center(
        child: Container(
          width: 420,
          height: 820,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.grey.shade700, width: 6),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.6),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Container(
                height: 70,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF6A5ACD), Color(0xFF483D8B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
                ),
                alignment: Alignment.center,
                child: const Text(
                  "✨ ตู้จำหน่ายสินค้าอัตโนมัติ ✨",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              // Main screen (inside)
              Expanded(
                child: Container(
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (isPreparing || isFinished || isQRShowing)
                        ? Colors.white
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white, width: 4),
                  ),
                  child: Stack(
                    children: [
                      // Product grid (opacity lowered when overlay visible)
                      Opacity(
                        opacity: (isPreparing || isFinished || isQRShowing) ? 0.25 : 1,
                        child: GridView.builder(
                          padding: const EdgeInsets.all(10),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 0.72,
                          ),
                          itemCount: products.length,
                          itemBuilder: (context, index) {
                            final p = products[index];
                            final isOut = p.stock <= 0;
                            final qtySelected = cart[index] ?? 0;
                            return GestureDetector(
                              onTap: (isOut || isPreparing || isFinished || isQRShowing)
                                  ? null
                                  : () => toggleCartIndex(index),
                              onLongPress: (isOut || isPreparing || isFinished || isQRShowing)
                                  ? null
                                  : () => removeOneFromCartIndex(index),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: cart.containsKey(index) ? Colors.deepPurpleAccent : Colors.grey.shade400,
                                    width: cart.containsKey(index) ? 3 : 2,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.all(8.0),
                                        child: Image.asset(
                                          p.imagePath,
                                          fit: BoxFit.contain,
                                          errorBuilder: (c, e, s) => const Icon(Icons.image_not_supported, size: 36),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      color: Colors.deepPurple,
                                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              p.name,
                                              style: const TextStyle(color: Colors.white, fontSize: 12),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text("${p.price}฿",
                                              style: const TextStyle(
                                                color: Colors.yellowAccent,
                                                fontWeight: FontWeight.bold,
                                              )),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text("เหลือ ${p.stock}", style: TextStyle(fontSize: 11, color: p.stock <= 0 ? Colors.red : Colors.grey.shade700)),
                                         
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      // QR overlay
                      if (isQRShowing)
                        Center(
                          
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              QrImageView(
                                data: "https://promptpay.io/0123456789/${cartTotal()}",
                                size: 200,
                                backgroundColor: Colors.white,
                              ),
                              const SizedBox(height: 12),
                              const Text("กรุณาสแกนเพื่อชำระเงิน", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: cancelQRPayment,
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                                child: const Text("ยกเลิก", style: TextStyle(color: Colors.white)),
                              )
                            ],
                          ),
                        ),

                      // Preparing overlay
                      if (isPreparing)
                        const Center(
                          child: Text("⏳ กำลังเตรียมสินค้า...", style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                        ),

                      // Finished overlay
                      if (isFinished)
                        const Center(
                          child: Text("✅ เสร็จสิ้น\nกรุณารับสินค้าที่ช่องด้านล่าง",
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                ),
              ),

              // ---------------- Digital status display ----------------
Container(
  height: 80,
  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
  padding: const EdgeInsets.symmetric(horizontal: 12),
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [Colors.deepPurple.shade400, Colors.deepPurple.shade300],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.circular(14),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.25),
        blurRadius: 8,
        offset: const Offset(0, 4),
      )
    ],
  ),
  alignment: Alignment.center,
  child: Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Expanded(
        child: Text(
          statusMessage,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
            fontFamily: "Courier",
          ),
          textAlign: TextAlign.center,
        ),
      ),
      if (cart.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(left: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.purpleAccent.shade100, Colors.purpleAccent.shade200],
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 4,
                offset: const Offset(0, 2),
              )
            ],
          ),
          child: Text(
            "${cartCount()} ชิ้น  |  ${cartTotal()}฿",
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
    ],
  ),
),

// ---------------- Buttons + pickup slot ----------------
Padding(
                 padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                 child: Row(
                   children: [
                     Expanded(
                       child: ElevatedButton(
                         onPressed: (cart.isEmpty || isPreparing || isFinished || isQRShowing) ? null : openPaymentPopup,
                         style: ElevatedButton.styleFrom(
                           backgroundColor:  Colors.grey.shade200,
                           padding: const EdgeInsets.symmetric(vertical: 16),
                           shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                           shadowColor: Colors.deepPurple.shade300,
                         ),
                         child: const Text("จ่ายเงินสด", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, )),
                     ),
                    ),
      const SizedBox(width: 10),
      Expanded(
        child: ElevatedButton(
          onPressed: (cart.isEmpty || isPreparing || isFinished || isQRShowing) ? null : startQRPaymentFlow,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.grey.shade200,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            shadowColor: Colors.deepPurple.shade300,
            elevation: 6,
          ),
          child: const Text("สแกนจ่าย",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, )),
        ),
      ),
      const SizedBox(width: 10),
      GestureDetector(
        onTap: () {
          if (isFinished) openPurchaseDetailAndReset();
        },
        child: Container(
          width: 150,
          height: 56,
          decoration: BoxDecoration(
            gradient: isFinished
                ? LinearGradient(colors: [Colors.purple.shade300, Colors.purple.shade400])
                : LinearGradient(colors: [Colors.grey.shade500, Colors.grey.shade600]),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.25),
                blurRadius: 4,
                offset: const Offset(0, 3),
              )
            ],
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text("ช่องรับสินค้า", style: TextStyle(color: Colors.white, fontSize: 12)),
              if (isFinished)
                const Text("กดเพื่อรับ", style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))
            ],
          ),
        ),
      ),
    ],
  ),
),

            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- RewardPhonePopup ----------------
class RewardPhonePopup extends StatefulWidget {
  final void Function(String phone) onCollected;
  final VoidCallback onSkip;

  const RewardPhonePopup({super.key, required this.onCollected, required this.onSkip});

  @override
  State<RewardPhonePopup> createState() => _RewardPhonePopupState();
}

class _RewardPhonePopupState extends State<RewardPhonePopup> {
  final TextEditingController controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void confirm() {
    final phone = controller.text.trim();
    widget.onCollected(phone);
    Navigator.pop(context);
  }

  void skip() {
    widget.onSkip();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Container(
        padding: const EdgeInsets.all(18),
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star, color: Colors.amber, size: 56),
            const SizedBox(height: 8),
            const Text("สะสมแต้ม", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text("กรอกเบอร์โทรเพื่อสะสมแต้มของคุณ", textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              decoration: InputDecoration(
                labelText: "เบอร์โทรศัพท์",
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                
                Expanded(
                  child: ElevatedButton(
                    onPressed: skip,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.grey),
                    child: const Text("ข้าม", style: TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: confirm,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple),
                    child: const Text("ยืนยัน", style: TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}

// ---------------- PaymentPopup (cash) ----------------
class PaymentPopup extends StatefulWidget {
  final int totalPrice;
  final void Function(int paid, int change) onSuccess;

  const PaymentPopup({super.key, required this.totalPrice, required this.onSuccess});

  @override
  State<PaymentPopup> createState() => _PaymentPopupState();
}

class _PaymentPopupState extends State<PaymentPopup> {
  int insertedMoney = 0;

  final List<int> coinOptions = [1, 2, 5, 10];
  final List<int> bankOptions = [20, 50, 100, 500, 1000];

  Widget coinWidget(int value) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(colors: [Colors.amber, Colors.orange]),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.18), blurRadius: 4)],
          border: Border.all(color: Colors.brown.shade300, width: 1.3),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.circle, size: 18, color: Colors.white70),
            Text("$value", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget bankWidget(int value) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 84,
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const LinearGradient(colors: [Color(0xFF43A047), Color(0xFF2E7D32)]),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 4)],
          border: Border.all(color: Colors.black12, width: 1),
        ),
        alignment: Alignment.center,
        child: Text("฿$value", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  void addMoney(int v) {
    setState(() {
      insertedMoney += v;
    });
  }

  void confirmPayment() {
    final int price = widget.totalPrice;
    if (insertedMoney < price) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("ยอดเงินไม่พอ")));
      return;
    }
    final change = insertedMoney - price;
    widget.onSuccess(insertedMoney, change);
  }

  @override
  Widget build(BuildContext context) {
    final int price = widget.totalPrice;
    final int change = insertedMoney - price;

     return Dialog(
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  backgroundColor: Colors.grey.shade100, // เปลี่ยนพื้นหลังให้สว่าง
  child: Container(
    width: 420,
    padding: const EdgeInsets.all(14),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Header
        Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF8E2DE2), Color(0xFF4A00E0)]), // ม่วงไล่เฉด
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          child: const Text(
            "💵 ชำระเงิน (ลาก/กด)",
            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 12),

        // Drag target / display
        DragTarget<Map<String, dynamic>>(
          onAccept: (data) {
            final int v = data['value'] as int;
            addMoney(v);
          },
          builder: (context, candidateData, rejected) {
            return Container(
              height: 96,
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: Colors.deepPurple.shade50, // เปลี่ยนสีพื้นกล่องรับเงิน
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.deepPurple, width: 3), // ขอบสีม่วงเข้ม
              ),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "💸 ช่องรับเงิน (ลากเหรียญ/แบงก์มาวาง หรือกดด้านล่าง)",
                    style: TextStyle(color: Colors.deepPurple, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "ยอดที่ใส่: $insertedMoney ฿",
                    style: const TextStyle(color: Colors.deepPurple, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            );
          },
        ),

        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Text("เหรียญ", style: TextStyle(fontSize: 14, color: Colors.deepPurple.shade700, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: coinOptions.map((v) {
            return Draggable<Map<String, dynamic>>(
              data: {'type': 'coin', 'value': v},
              feedback: coinWidget(v),
              childWhenDragging: Opacity(opacity: 0.4, child: coinWidget(v)),
              child: GestureDetector(
                onTap: () => addMoney(v),
                child: coinWidget(v),
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: Text("แบงก์", style: TextStyle(fontSize: 14, color: Colors.green.shade800, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: bankOptions.map((v) {
            return Draggable<Map<String, dynamic>>(
              data: {'type': 'bank', 'value': v},
              feedback: bankWidget(v),
              childWhenDragging: Opacity(opacity: 0.4, child: bankWidget(v)),
              child: GestureDetector(
                onTap: () => addMoney(v),
                child: bankWidget(v),
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text("ราคาทั้งหมด: $price ฿", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            Text("ใส่แล้ว: $insertedMoney ฿", style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          ],
        ),
        if (change > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6.0),
            child: Text("เงินทอน: $change ฿", style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold)),
          ),

        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: () {
                  setState(() => insertedMoney = 0);
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.grey.shade600, // ปรับปุ่มยกเลิกสีเทาเข้ม
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text("ยกเลิก", style: TextStyle(fontSize: 16, color: Colors.white)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                onPressed: insertedMoney >= price ? confirmPayment : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple.shade700, // ปรับปุ่มจ่ายเงินสีส้มสด
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text("✅ ชำระเงิน", style: TextStyle(fontSize: 16, color: Colors.white)),
              ),
            ),
          ],
        ),
      ],
    ),
  ),
);

  }
}

// ---------------- PurchaseDetailPopup (after finished) ----------------
class PurchaseDetailPopup extends StatelessWidget {
  final int paid;
  final int change;
  final VoidCallback onClose;
  final List<Map<String, dynamic>> products; // product + qty

  const PurchaseDetailPopup({
    super.key,
    required this.paid,
    required this.change,
    required this.onClose,
    this.products = const [], // default ว่าง
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 340,
        padding: const EdgeInsets.all(18),
        child: SingleChildScrollView( // เผื่อสินค้ามาก
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 60),
              const SizedBox(height: 12),
              const Text("การซื้อสำเร็จ!", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const Divider(thickness: 1.2, height: 24),

              // ---------------- แสดงรายการสินค้า ----------------
              if (products.isNotEmpty)
                Column(
                  children: products.map((e) {
                    final p = e['product'] as Product;
                    final qty = e['qty'] as int;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              p.imagePath,
                              width: 50,
                              height: 50,
                              fit: BoxFit.cover,
                              errorBuilder: (c, e, s) => const Icon(Icons.image_not_supported, size: 40),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text("${p.name} x$qty", style: const TextStyle(fontSize: 16)),
                          ),
                          Text("${p.price * qty}฿", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    );
                  }).toList(),
                ),

              if (products.isNotEmpty) const Divider(thickness: 1.2, height: 24),

              Text("ชำระ: $paid บาท", style: const TextStyle(fontSize: 16)),
              Text("เงินทอน: $change บาท", style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 18),
              const Text("ขอบคุณที่ใช้บริการตู้จำหน่ายสินค้าอัตโนมัติ 🙏", textAlign: TextAlign.center),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: onClose,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 30),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text("ปิด", style: TextStyle(color: Colors.white, fontSize: 16)),
              )
            ],
          ),
        ),
      ),
    );
  }
}
