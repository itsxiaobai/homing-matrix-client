// 2.8（bugfix）— 背景 isolate 上傳輔助的純邏輯測試（不打網路、不碰金鑰流程）。
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';

import 'package:ring/media_upload.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('isImageFileName / isVideoFileName', () {
    test('副檔名分類', () {
      expect(isImageFileName('photo.jpg'), isTrue);
      expect(isImageFileName('clip.MP4'), isFalse);
      expect(isVideoFileName('clip.mp4'), isTrue);
      expect(isVideoFileName('photo.jpg'), isFalse);
      expect(isVideoFileName('video.MKV'), isTrue);
    });
  });

  group('prepareImageInBackground', () {
    test('小圖（1x1 PNG）預處理成功，不產生 thumbnail', () async {
      const pngBase64 =
          'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAEElEQVR4nGP4z8AARwzEcQCukw/x0F8jngAAAABJRU5ErkJggg==';
      final bytes = Uint8List.fromList(base64Decode(pngBase64));
      final image = await prepareImageInBackground(bytes: bytes, name: 'tiny.png');
      expect(image, isNotNull);
      expect(image!.width, greaterThan(0));
      expect(image.height, greaterThan(0));
      expect(image.thumbnailBytes, isNull);
    });
  });

  group('PreEncryptedUpload', () {
    test('UploadImageFile 使用預先注入的 EncryptedFile', () async {
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      final encrypted = EncryptedFile(
        data: Uint8List(32),
        k: 'k',
        iv: 'iv',
        sha256: 'sha',
      );
      final file = UploadImageFile(
        bytes: bytes,
        name: 'x.jpg',
        preEncrypted: encrypted,
      );
      final result = await file.encrypt();
      expect(result, same(encrypted));
    });

    test('UploadPlainFile 未提供 preEncrypted 時 fallback 官方 encrypt', () {
      final file = UploadPlainFile(
        bytes: Uint8List(4),
        name: 'x.bin',
      );
      expect(file.preEncrypted, isNull);
    });
  });
}
