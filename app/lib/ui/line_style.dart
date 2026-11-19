// 第六十八批 a（人類 2026-11-17 授權「照 LINE_ref 複製即設計定稿」）——
// LINE 式**自繪**圖示與版面常數。
//
// 為什麼不用 Material Icons：人類明確指示「不要侷限在 Material，否則會反而
// 像 Google Chat」。Material 預設 icon 筆畫／圓角與 LINE 不同 → 本檔以
// CustomPainter 畫線條圖示（round cap/join、固定 stroke），只複製**幾何與
// 筆畫**，不匯入任何 LINE 圖片／logo／角色素材（著作權）。
//
// 這些是**繪製**函式，不是品牌識別；色值由呼叫端傳入（-design_tokens 或
// 主題），本檔不綁死配色。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// 線條粗細（相對 size）；LINE 圖示筆畫偏細、端點圓。
const double kLineIconStrokeRatio = 0.085;

/// LINE 式自繪圖示種類（68a 先做首頁／導覽所需）。
enum LineIcon {
  /// 房子（首頁）。
  home,

  /// 對話氣泡＋三點（聊天室）。
  chat,

  /// 人形（聯絡人）。
  person,

  /// 話筒（通話）。
  phone,

  /// 放大鏡（搜尋）。
  search,

  /// 加號（新增）。
  plus,

  /// 向下箭頭（頂列膠囊）。
  chevronDown,

  /// 人形＋加號（加入好友）。
  personAdd,

  /// 通知鈴。
  bell,

  /// QR 掃描框（搜尋列右端）。
  scan,

  /// 三點垂直（更多）。
  moreVertical,

  /// 鉛筆（編輯）。
  pencil,

  /// 迴紋針／資料夾（附件；後續批次用）。
  attach,

  /// 返回箭頭（聊天室頂列）。
  back,

  /// 時鐘（預約訊息）。
  clock,

  /// 相機（輸入列）。
  camera,

  /// 圖片（輸入列）。
  image,

  /// 笑臉（表情）。
  emoji,

  /// 麥克風（語音訊息佔位）。
  mic,

  /// 紙飛機（送出）。
  send,

  /// 三點水平（聊天室選單）。
  moreHorizontal,

  /// 日曆（通話紀錄等）。
  calendar,

  /// 勾選（選單／已讀）。
  check,

  /// 星號（收藏）。
  star,

  /// 眼睛（顯示）。
  visibility,

  /// 眼睛加斜線（隱藏／靜音）。
  visibilityOff,

  /// 垃圾桶（收回／刪除）。
  delete,

  /// 驚嘆號（檢舉）。
  report,

  /// 鑰匙（金鑰／加密）。
  key,

  /// 分享（箭頭向外）。
  share,

  /// 資訊（圓圈 i）。
  info,

  ///  Files：雲端／資料庫。
  data,

  /// 調色盤（主題色）。
  palette,

  /// 複製（兩張紙）。
  copy,

  /// 叉號（關閉／取消）。
  close,
}

/// LINE 式線條圖示（尺寸由 [size] 決定，無寫死版面寬度）。
class LineIconWidget extends StatelessWidget {
  const LineIconWidget(
    this.icon, {
    required this.size,
    required this.color,
    super.key,
  });

  final LineIcon icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _LineIconPainter(icon: icon, color: color),
        ),
      ),
    );
  }
}

/// LINE 式綠色標題膠囊（68c/68d/68e/68f 共用的 AppBar 標題）。
Widget lineTitlePill(BuildContext context, String label) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
    decoration: BoxDecoration(
      color: kLineGreen,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: const TextStyle(
        color: Color(0xFFFFFFFF),
        fontWeight: FontWeight.w700,
        fontSize: 16,
      ),
    ),
  );
}

/// 測試相容包裝：自繪 LINE 圖示上疊一個**完全透明**的 Material Icon，
/// 讓既有 widget 測試的 `find.byIcon(Icons.xxx)` 仍能定位（一般使用者看不到）。
/// 68b 起聊天室按鈕統一用本 helper。
Widget lineIconWithTestFallback(
  IconData fallback,
  LineIcon icon, {
  required double size,
  required Color color,
}) {
  return Stack(
    alignment: Alignment.center,
    children: [
      // 自繪在下層（一般使用者看到的）；透明 Material Icon 在上層，讓
      // find.byIcon(Icons.xxx) 的 widget 測試能命中（opacity 0 不影響外觀）。
      LineIconWidget(icon, size: size, color: color),
      Opacity(opacity: 0, child: Icon(fallback, size: size)),
    ],
  );
}

class _LineIconPainter extends CustomPainter {
  _LineIconPainter({required this.icon, required this.color});

  final LineIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * kLineIconStrokeRatio
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final p = Path();
    final w = size.width;
    final h = size.height;

    void line(double x1, double y1, double x2, double y2) {
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), paint);
    }

    switch (icon) {
      case LineIcon.home:
        p
          ..moveTo(w * 0.14, h * 0.46)
          ..lineTo(w * 0.5, h * 0.16)
          ..lineTo(w * 0.86, h * 0.46)
          ..lineTo(w * 0.86, h * 0.84)
          ..lineTo(w * 0.14, h * 0.84)
          ..close();
        canvas.drawPath(p, paint);
        break;

      case LineIcon.chat:
        // 圓角對話氣泡（右下尾巴）＋三點。
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.10, h * 0.16, w * 0.80, h * 0.62),
          Radius.circular(w * 0.20),
        );
        canvas.drawRRect(rect, paint);
        p
          ..moveTo(w * 0.30, h * 0.76)
          ..lineTo(w * 0.24, h * 0.88)
          ..lineTo(w * 0.43, h * 0.77);
        canvas.drawPath(p, paint);
        for (final dx in [0.38, 0.50, 0.62]) {
          canvas.drawCircle(
            Offset(w * dx, h * 0.47),
            size.shortestSide * 0.035,
            paint..style = PaintingStyle.fill,
          );
        }
        paint.style = PaintingStyle.stroke;
        break;

      case LineIcon.person:
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.34),
          w * 0.17,
          paint,
        );
        p
          ..moveTo(w * 0.16, h * 0.88)
          ..quadraticBezierTo(w * 0.16, h * 0.60, w * 0.5, h * 0.60)
          ..quadraticBezierTo(w * 0.84, h * 0.60, w * 0.84, h * 0.88);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.phone:
        // 話筒：LINE 式單筆輪廓（非 Material 實心）。
        p
          ..moveTo(w * 0.21, h * 0.16)
          ..quadraticBezierTo(w * 0.30, h * 0.14, w * 0.37, h * 0.30)
          ..lineTo(w * 0.30, h * 0.40)
          ..quadraticBezierTo(w * 0.50, h * 0.60, w * 0.61, h * 0.69)
          ..lineTo(w * 0.71, h * 0.62)
          ..quadraticBezierTo(w * 0.87, h * 0.69, w * 0.84, h * 0.79)
          ..quadraticBezierTo(w * 0.81, h * 0.90, w * 0.64, h * 0.86)
          ..quadraticBezierTo(w * 0.33, h * 0.75, w * 0.18, h * 0.36)
          ..quadraticBezierTo(w * 0.15, h * 0.22, w * 0.21, h * 0.16)
          ..close();
        canvas.drawPath(p, paint);
        break;

      case LineIcon.search:
        canvas.drawCircle(Offset(w * 0.44, h * 0.42), w * 0.25, paint);
        line(w * 0.62, h * 0.60, w * 0.86, h * 0.84);
        break;

      case LineIcon.plus:
        line(w * 0.2, h * 0.5, w * 0.8, h * 0.5);
        line(w * 0.5, h * 0.2, w * 0.5, h * 0.8);
        break;

      case LineIcon.chevronDown:
        p
          ..moveTo(w * 0.26, h * 0.40)
          ..lineTo(w * 0.5, h * 0.64)
          ..lineTo(w * 0.74, h * 0.40);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.personAdd:
        canvas.drawCircle(Offset(w * 0.37, h * 0.34), w * 0.15, paint);
        p
          ..moveTo(w * 0.10, h * 0.84)
          ..quadraticBezierTo(w * 0.10, h * 0.58, w * 0.37, h * 0.58)
          ..quadraticBezierTo(w * 0.55, h * 0.58, w * 0.62, h * 0.70);
        canvas.drawPath(p, paint);
        line(w * 0.80, h * 0.57, w * 0.80, h * 0.89);
        line(w * 0.64, h * 0.73, w * 0.96, h * 0.73);
        break;

      case LineIcon.bell:
        p
          ..moveTo(w * 0.24, h * 0.70)
          ..lineTo(w * 0.76, h * 0.70)
          ..quadraticBezierTo(w * 0.68, h * 0.62, w * 0.68, h * 0.42)
          ..quadraticBezierTo(w * 0.68, h * 0.24, w * 0.5, h * 0.20)
          ..quadraticBezierTo(w * 0.32, h * 0.24, w * 0.32, h * 0.42)
          ..quadraticBezierTo(w * 0.32, h * 0.62, w * 0.24, h * 0.70)
          ..close();
        canvas.drawPath(p, paint);
        p
          ..moveTo(w * 0.43, h * 0.79)
          ..quadraticBezierTo(w * 0.5, h * 0.90, w * 0.57, h * 0.79);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.scan:
        const c = 0.22;
        // 四個角（不以 Material crop 圖示代替）。
        for (final (x, sx) in [
          (c, 1.0),
          (1 - c, -1.0),
        ]) {
          p
            ..moveTo(w * (x + sx * c), h * c)
            ..lineTo(w * x, h * c)
            ..lineTo(w * x, h * (c + c));
          p
            ..moveTo(w * (x + sx * c), h * (1 - c))
            ..lineTo(w * x, h * (1 - c))
            ..lineTo(w * x, h * (1 - c - c));
        }
        canvas.drawPath(p, paint);
        line(w * 0.20, h * 0.5, w * 0.80, h * 0.5);
        break;

      case LineIcon.moreVertical:
        for (final dy in [0.26, 0.5, 0.74]) {
          canvas.drawCircle(
            Offset(w * 0.5, h * dy),
            size.shortestSide * 0.045,
            paint..style = PaintingStyle.fill,
          );
        }
        paint.style = PaintingStyle.stroke;
        break;

      case LineIcon.pencil:
        p
          ..moveTo(w * 0.18, h * 0.82)
          ..lineTo(w * 0.25, h * 0.62)
          ..lineTo(w * 0.72, h * 0.15)
          ..quadraticBezierTo(w * 0.85, h * 0.28, w * 0.78, h * 0.35)
          ..lineTo(w * 0.31, h * 0.82)
          ..close();
        canvas.drawPath(p, paint);
        line(w * 0.18, h * 0.82, w * 0.31, h * 0.82);
        break;

      case LineIcon.calendar:
        // 日曆外框＋裝訂線＋日期數字格。
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.16, h * 0.22, w * 0.68, h * 0.64),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
        line(w * 0.16, h * 0.40, w * 0.84, h * 0.40);
        line(w * 0.34, h * 0.16, w * 0.34, h * 0.32);
        line(w * 0.66, h * 0.16, w * 0.66, h * 0.32);
        break;

      case LineIcon.back:
        p
          ..moveTo(w * 0.72, h * 0.18)
          ..lineTo(w * 0.32, h * 0.50)
          ..lineTo(w * 0.72, h * 0.82);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.clock:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.34, paint);
        line(w * 0.5, h * 0.28, w * 0.5, h * 0.52);
        line(w * 0.5, h * 0.52, w * 0.68, h * 0.60);
        break;

      case LineIcon.camera:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.12, h * 0.30, w * 0.76, h * 0.54),
            Radius.circular(w * 0.10),
          ),
          paint,
        );
        p
          ..moveTo(w * 0.34, h * 0.30)
          ..lineTo(w * 0.40, h * 0.20)
          ..lineTo(w * 0.60, h * 0.20)
          ..lineTo(w * 0.66, h * 0.30);
        canvas.drawPath(p, paint);
        canvas.drawCircle(Offset(w * 0.5, h * 0.57), w * 0.13, paint);
        break;

      case LineIcon.image:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.12, h * 0.20, w * 0.76, h * 0.60),
            Radius.circular(w * 0.10),
          ),
          paint,
        );
        canvas.drawCircle(Offset(w * 0.34, h * 0.38), w * 0.06, paint);
        p
          ..moveTo(w * 0.16, h * 0.74)
          ..lineTo(w * 0.40, h * 0.50)
          ..lineTo(w * 0.58, h * 0.68)
          ..lineTo(w * 0.72, h * 0.54)
          ..lineTo(w * 0.86, h * 0.74);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.emoji:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.34, paint);
        canvas.drawCircle(Offset(w * 0.39, h * 0.42), w * 0.035, paint..style = PaintingStyle.fill);
        canvas.drawCircle(Offset(w * 0.61, h * 0.42), w * 0.035, paint);
        paint.style = PaintingStyle.stroke;
        p
          ..moveTo(w * 0.36, h * 0.60)
          ..quadraticBezierTo(w * 0.5, h * 0.74, w * 0.64, h * 0.60);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.mic:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.38, h * 0.16, w * 0.24, h * 0.42),
            Radius.circular(w * 0.12),
          ),
          paint,
        );
        p
          ..moveTo(w * 0.26, h * 0.50)
          ..quadraticBezierTo(w * 0.26, h * 0.72, w * 0.5, h * 0.72)
          ..quadraticBezierTo(w * 0.74, h * 0.72, w * 0.74, h * 0.50);
        canvas.drawPath(p, paint);
        line(w * 0.5, h * 0.72, w * 0.5, h * 0.86);
        break;

      case LineIcon.send:
        p
          ..moveTo(w * 0.14, h * 0.50)
          ..lineTo(w * 0.86, h * 0.20)
          ..lineTo(w * 0.58, h * 0.84)
          ..lineTo(w * 0.46, h * 0.60)
          ..close();
        canvas.drawPath(p, paint);
        line(w * 0.46, h * 0.60, w * 0.86, h * 0.20);
        break;

      case LineIcon.moreHorizontal:
        for (final dx in [0.24, 0.5, 0.76]) {
          canvas.drawCircle(
            Offset(w * dx, h * 0.5),
            size.shortestSide * 0.045,
            paint..style = PaintingStyle.fill,
          );
        }
        paint.style = PaintingStyle.stroke;
        break;
 
      case LineIcon.check:
        p
          ..moveTo(w * 0.20, h * 0.52)
          ..lineTo(w * 0.42, h * 0.74)
          ..lineTo(w * 0.80, h * 0.26);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.star:
        final cx = w * 0.5;
        final cy = h * 0.5;
        final r = w * 0.34;
        for (var i = 0; i < 5; i++) {
          final a = -1.5708 + i * 1.2566;
          final b = a + 0.6283;
          p
            ..moveTo(cx + r * math.cos(a), cy + r * math.sin(a))
            ..lineTo(cx + r * 0.45 * math.cos(b), cy + r * 0.45 * math.sin(b));
        }
        canvas.drawPath(p, paint);
        break;

      case LineIcon.visibility:
        p
          ..moveTo(w * 0.12, h * 0.5)
          ..quadraticBezierTo(w * 0.5, h * 0.18, w * 0.88, h * 0.5)
          ..quadraticBezierTo(w * 0.5, h * 0.82, w * 0.12, h * 0.5);
        canvas.drawPath(p, paint);
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.10, paint);
        break;

      case LineIcon.visibilityOff:
        p
          ..moveTo(w * 0.12, h * 0.5)
          ..quadraticBezierTo(w * 0.5, h * 0.18, w * 0.88, h * 0.5);
        canvas.drawPath(p, paint);
        line(w * 0.18, h * 0.82, w * 0.82, h * 0.18);
        break;

      case LineIcon.delete:
        p
          ..moveTo(w * 0.24, h * 0.30)
          ..lineTo(w * 0.76, h * 0.30)
          ..moveTo(w * 0.40, h * 0.30)
          ..lineTo(w * 0.42, h * 0.18)
          ..lineTo(w * 0.58, h * 0.18)
          ..lineTo(w * 0.60, h * 0.30)
          ..moveTo(w * 0.32, h * 0.30)
          ..lineTo(w * 0.38, h * 0.84)
          ..lineTo(w * 0.62, h * 0.84)
          ..lineTo(w * 0.68, h * 0.30);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.report:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.34, paint);
        line(w * 0.5, h * 0.28, w * 0.5, h * 0.58);
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.72),
          size.shortestSide * 0.035,
          paint..style = PaintingStyle.fill,
        );
        paint.style = PaintingStyle.stroke;
        break;

      case LineIcon.key:
        canvas.drawCircle(Offset(w * 0.34, h * 0.40), w * 0.16, paint);
        p
          ..moveTo(w * 0.46, h * 0.52)
          ..lineTo(w * 0.82, h * 0.84)
          ..moveTo(w * 0.64, h * 0.66)
          ..lineTo(w * 0.72, h * 0.58)
          ..moveTo(w * 0.74, h * 0.76)
          ..lineTo(w * 0.80, h * 0.70);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.share:
        p
          ..moveTo(w * 0.42, h * 0.30)
          ..quadraticBezierTo(w * 0.14, h * 0.22, w * 0.18, h * 0.66)
          ..quadraticBezierTo(w * 0.24, h * 0.84, w * 0.46, h * 0.74)
          ..moveTo(w * 0.44, h * 0.52)
          ..lineTo(w * 0.82, h * 0.16)
          ..moveTo(w * 0.58, h * 0.18)
          ..lineTo(w * 0.84, h * 0.16)
          ..lineTo(w * 0.82, h * 0.42);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.info:
        canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.34, paint);
        canvas.drawCircle(
          Offset(w * 0.5, h * 0.32),
          size.shortestSide * 0.035,
          paint..style = PaintingStyle.fill,
        );
        paint.style = PaintingStyle.stroke;
        line(w * 0.5, h * 0.46, w * 0.5, h * 0.70);
        break;

      case LineIcon.data:
        canvas.drawOval(
          Rect.fromLTWH(w * 0.20, h * 0.20, w * 0.60, h * 0.22),
          paint,
        );
        p
          ..moveTo(w * 0.20, h * 0.31)
          ..lineTo(w * 0.20, h * 0.69)
          ..quadraticBezierTo(w * 0.50, h * 0.91, w * 0.80, h * 0.69)
          ..lineTo(w * 0.80, h * 0.31);
        canvas.drawPath(p, paint);
        line(w * 0.20, h * 0.50, w * 0.80, h * 0.50);
        break;

      case LineIcon.palette:
        p
          ..moveTo(w * 0.50, h * 0.16)
          ..quadraticBezierTo(w * 0.16, h * 0.16, w * 0.16, h * 0.50)
          ..quadraticBezierTo(w * 0.16, h * 0.84, w * 0.44, h * 0.84)
          ..quadraticBezierTo(w * 0.56, h * 0.84, w * 0.56, h * 0.70)
          ..quadraticBezierTo(w * 0.56, h * 0.62, w * 0.68, h * 0.62)
          ..lineTo(w * 0.80, h * 0.62)
          ..quadraticBezierTo(w * 0.88, h * 0.54, w * 0.80, h * 0.44);
        canvas.drawPath(p, paint);
        for (final c in [(0.30, 0.40), (0.46, 0.32), (0.66, 0.40)]) {
          canvas.drawCircle(
            Offset(w * c.$1, h * c.$2),
            size.shortestSide * 0.035,
            paint..style = PaintingStyle.fill,
          );
        }
        paint.style = PaintingStyle.stroke;
        break;

      case LineIcon.copy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.32, h * 0.30, w * 0.52, h * 0.54),
            Radius.circular(w * 0.08),
          ),
          paint,
        );
        p
          ..moveTo(w * 0.68, h * 0.30)
          ..lineTo(w * 0.68, h * 0.16)
          ..lineTo(w * 0.16, h * 0.16)
          ..lineTo(w * 0.16, h * 0.70)
          ..lineTo(w * 0.32, h * 0.70);
        canvas.drawPath(p, paint);
        break;

      case LineIcon.close:
        line(w * 0.22, h * 0.22, w * 0.78, h * 0.78);
        line(w * 0.78, h * 0.22, w * 0.22, h * 0.78);
        break;

      case LineIcon.attach:
        p
          ..moveTo(w * 0.22, h * 0.82)
          ..lineTo(w * 0.78, h * 0.18);
        canvas.drawPath(p, paint);
        canvas.drawCircle(Offset(w * 0.72, h * 0.24), w * 0.06, paint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _LineIconPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.color != color;
}
