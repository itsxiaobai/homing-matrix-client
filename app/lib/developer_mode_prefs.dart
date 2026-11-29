// 第 135 批：開發人員模式偏好（本機、預設關閉）。
//
// 關閉時隱藏檢查功能：聊天室 ⋮ 的「訊息載入診斷」與設定頁的「診斷資訊」。
// 只存本機 kv，不送伺服器；開關本身是設定裡的獨立一項。
import 'package:flutter/foundation.dart';

import 'app_settings.dart';

final ValueNotifier<bool> ringDeveloperMode = ValueNotifier<bool>(false);

const String _kDeveloperMode = 'developer_mode';

Future<void> loadDeveloperModePref() async {
  try {
    ringDeveloperMode.value = (await AppSettings.get(_kDeveloperMode)) == '1';
  } on Object {
    ringDeveloperMode.value = false;
  }
}

Future<void> setDeveloperMode(bool on) async {
  ringDeveloperMode.value = on;
  try {
    await AppSettings.set(_kDeveloperMode, on ? '1' : '0');
  } on Object {
    // 落盤失敗時仍維持本次行程的開關狀態。
  }
}
