// 2.8 上傳輔助：背景 isolate 預處理（SDK 官方 API 前置）
// - 圖片縮圖（MatrixImageFile.resizeImplementation）與檔案加密
//   （MatrixFile.encrypt / MatrixFile.encryptFile）皆改於背景 isolate 執行，
//   避免主 isolate 因 CPU 密集作業卡住 UI（Android ANR）。
// - 加密仍完全透過 SDK 官方函式：SDK `encryptFile` 內部做 AES-CTR + SHA-256；
//   App 端不寫任何演算法、金鑰或雜湊邏輯，只預先取得 SDK 回傳的 EncryptedFile 再注入。
import 'dart:isolate';
import 'dart:typed_data';

import 'package:matrix/matrix.dart';

/// 官方縮圖尺寸（Client.defaultThumbnailSize）。大於此尺寸才產生縮圖。
const int kRingMaxThumbnailDimension = 800;

/// 上傳前下採樣上限（人類批准 2026-11-06「圖片傳送慢」修復）：
/// 相機／相簿原圖常為 12MP（數 MB），全尺寸直接上傳造成
/// ①上傳量大（Element X 快的主因之一）②matrix.org 429 限流失敗率上升。
/// 大於此邊界才在背景 isolate 下採樣；小於等於則原檔直接送。
const int kRingMaxImageSendDimension = 1920;

/// 下採樣後的上傳資料（純資料，可在任何 isolate 傳遞）。
class ResizedImage {
  const ResizedImage({
    required this.bytes,
    required this.width,
    required this.height,
    this.mimeType,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final String? mimeType;
}

class ImagePreparation {
  const ImagePreparation({
    required this.width,
    required this.height,
    this.blurhash,
    this.thumbnailBytes,
    this.thumbnailWidth,
    this.thumbnailHeight,
    this.thumbnailBlurhash,
    this.thumbnailMimeType,
    this.upload,
  });

  final int width;
  final int height;
  final String? blurhash;

  /// 上傳用下採樣資料；null＝原檔小於 [kRingMaxImageSendDimension]，直接送原檔。
  final ResizedImage? upload;

  final Uint8List? thumbnailBytes;
  final int? thumbnailWidth;
  final int? thumbnailHeight;
  final String? thumbnailBlurhash;
  final String? thumbnailMimeType;

  MatrixImageFile? get thumbnail {
    final bytes = thumbnailBytes;
    if (bytes == null) {
      return null;
    }
    return MatrixImageFile(
      bytes: bytes,
      name: 'ring_thumb_${width}x$height',
      mimeType: thumbnailMimeType,
      width: thumbnailWidth,
      height: thumbnailHeight,
      blurhash: thumbnailBlurhash,
    );
  }
}

/// isolate 內（純資料）預處理結果：圖片 metadata＋上傳下採樣＋必要時縮圖。
class _ImageWorkResult {
  const _ImageWorkResult({
    required this.width,
    required this.height,
    this.blurhash,
    this.upload,
    this.thumb,
    this.thumbWidth,
    this.thumbHeight,
    this.thumbBlurhash,
    this.thumbMimeType,
  });

  final int width;
  final int height;
  final String? blurhash;
  final ResizedImage? upload;
  final Uint8List? thumb;
  final int? thumbWidth;
  final int? thumbHeight;
  final String? thumbBlurhash;
  final String? thumbMimeType;
}

/// 於背景 isolate 內做圖片 metadata／縮圖預處理，回傳主 isolate 可用的結果。
Future<ImagePreparation?> prepareImageInBackground({
  required Uint8List bytes,
  required String name,
}) async {
  final bytesTransfer = TransferableTypedData.fromList([bytes]);
  final work = await Isolate.run<_ImageWorkResult?>((() async {
    final buf = bytesTransfer.materialize();
    final data = buf.asUint8List();
    final meta = MatrixImageFile.calcMetadataImplementation(data);
    if (meta == null) {
      return null;
    }
    final width = meta.width;
    final height = meta.height;
    // 上傳用下採樣（慢傳修復）：大於 kRingMaxImageSendDimension 才縮。
    ResizedImage? upload;
    if (width > kRingMaxImageSendDimension ||
        height > kRingMaxImageSendDimension) {
      final resized = MatrixImageFile.resizeImplementation(
        MatrixImageFileResizeArguments(
          bytes: data,
          maxDimension: kRingMaxImageSendDimension,
          fileName: name,
          calcBlurhash: false,
        ),
      );
      if (resized != null && resized.bytes.lengthInBytes < data.lengthInBytes) {
        upload = ResizedImage(
          bytes: resized.bytes,
          width: resized.width,
          height: resized.height,
          mimeType: resized.mimeType,
        );
      }
    }
    final needsThumb = width > kRingMaxThumbnailDimension || height > kRingMaxThumbnailDimension;
    Uint8List? thumb;
    int? thumbWidth;
    int? thumbHeight;
    String? thumbBlurhash;
    String? thumbMimeType;
    if (needsThumb) {
      final resized = MatrixImageFile.resizeImplementation(
        MatrixImageFileResizeArguments(
          bytes: data,
          maxDimension: kRingMaxThumbnailDimension,
          fileName: name,
          calcBlurhash: true,
        ),
      );
      if (resized != null) {
        thumb = resized.bytes;
        thumbWidth = resized.width;
        thumbHeight = resized.height;
        thumbBlurhash = resized.blurhash;
        thumbMimeType = resized.mimeType;
      }
    }
    return _ImageWorkResult(
      width: width,
      height: height,
      blurhash: meta.blurhash,
      upload: upload,
      thumb: thumb,
      thumbWidth: thumbWidth,
      thumbHeight: thumbHeight,
      thumbBlurhash: thumbBlurhash,
      thumbMimeType: thumbMimeType,
    );
  }));

  if (work == null) {
    return null;
  }
  return ImagePreparation(
    width: work.width,
    height: work.height,
    blurhash: work.blurhash,
    upload: work.upload,
    thumbnailBytes: work.thumb,
    thumbnailWidth: work.thumbWidth,
    thumbnailHeight: work.thumbHeight,
    thumbnailBlurhash: work.thumbBlurhash,
    thumbnailMimeType: work.thumbMimeType,
  );
}

/// 於背景 isolate 內執行 SDK 官方檔案加密（AES-CTR + SHA-256），
/// 回傳 SDK 官方 `EncryptedFile`（加密結果僅含純資料，App 端不介入演算法）。
Future<EncryptedFile?> encryptFileInBackground(Uint8List bytes) async {
  final bytesTransfer = TransferableTypedData.fromList([bytes]);
  final encrypted = await Isolate.run<EncryptedFile?>((() async {
    final buf = bytesTransfer.materialize();
    final data = buf.asUint8List();
    return await encryptFile(data);
  }));
  if (encrypted == null) {
    throw StateError('SDK encryptFile 在背景 isolate 執行失敗');
  }
  return encrypted;
}

/// 預先加密（於背景執行）後注入給 `sendFileEvent` 使用的 SDK 檔案 subclass。
mixin PreEncryptedUpload on MatrixFile {
  EncryptedFile? get preEncrypted;

  @override
  Future<EncryptedFile> encrypt() {
    final pre = preEncrypted;
    if (pre != null) {
      return Future<EncryptedFile>.value(pre);
    }
    return super.encrypt();
  }
}

class UploadImageFile extends MatrixImageFile with PreEncryptedUpload {
  UploadImageFile({
    required super.bytes,
    required super.name,
    super.mimeType,
    int? width,
    int? height,
    String? blurhash,
    this.preEncrypted,
  });

  @override
  final EncryptedFile? preEncrypted;

  @override
  Future<MatrixImageFile?> generateThumbnail({
    int dimension = Client.defaultThumbnailSize,
    Future<MatrixImageFileResizedResponse?> Function(MatrixImageFileResizeArguments)? customImageResizer,
    NativeImplementations nativeImplementations = NativeImplementations.dummy,
  }) async {
    // 若沒有預先產生 thumbnail，跳過產生，避免主 isolate 再做一次重大的解碼／縮圖。
    return null;
  }
}

class UploadVideoFile extends MatrixVideoFile with PreEncryptedUpload {
  UploadVideoFile({
    required super.bytes,
    required super.name,
    super.mimeType,
    int? width,
    int? height,
    int? duration,
    this.preEncrypted,
  });

  @override
  final EncryptedFile? preEncrypted;
}

class UploadPlainFile extends MatrixFile with PreEncryptedUpload {
  UploadPlainFile({
    required super.bytes,
    required super.name,
    super.mimeType,
    this.preEncrypted,
  });

  @override
  final EncryptedFile? preEncrypted;
}

bool isImageFileName(String name) {
  final ext = name.contains('.')
      ? name.split('.').last.toLowerCase()
      : '';
  const imageExts = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'};
  return imageExts.contains(ext);
}

bool isVideoFileName(String name) {
  final ext = name.contains('.')
      ? name.split('.').last.toLowerCase()
      : '';
  const videoExts = {'mp4', 'mov', 'mkv', 'webm', '3gp', 'm4v', 'avi'};
  return videoExts.contains(ext);
}

/// 組裝送出用檔案（加密已預先在背景完成，注入 preEncrypted）。
/// `imageWidth/Height/MimeType`＝上傳資料下採樣後的尺寸／型別覆寫
/// （慢傳修復 2026-11-06）；null 時退回原始 metadata。
MatrixFile buildUploadFile({
  required Uint8List bytes,
  required String name,
  required bool isImage,
  required bool isVideo,
  ImagePreparation? image,
  int? imageWidth,
  int? imageHeight,
  String? imageMimeType,
  EncryptedFile? encrypted,
}) {
  if (isImage) {
    // m.image 需要 width／height／blurhash；預處理失敗則退回 plain（m.file）。
    return UploadImageFile(
      bytes: bytes,
      name: name,
      mimeType: imageMimeType,
      width: imageWidth ?? image?.width,
      height: imageHeight ?? image?.height,
      blurhash: image?.blurhash,
      preEncrypted: encrypted,
    );
  }
  if (isVideo) {
    return UploadVideoFile(
      bytes: bytes,
      name: name,
      preEncrypted: encrypted,
    );
  }
  return UploadPlainFile(
    bytes: bytes,
    name: name,
    preEncrypted: encrypted,
  );
}
