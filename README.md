---
AIGC:
    Label: "1"
    ContentProducer: 001191440300708461136T1XGW3
    ProduceID: 920cfa4af951d3edca35480aad9e0dd1_95d63557eebd11f1a20652540072b1e8
    ReservedCode1: gMv/QPPYphwA+Y+oheVb5LzDHUv67dBxq5A80oflXds+3MeeIqJnuwgfF9zMVOxqu2GGULDFMgWDW/sVekaWnnFYyqNNKhVP6lq52FKHp2szDvALI/FeNykVLhV8zSS0DPScsoK7XCYSoKV3ZcimCdZ2wMBTGUtvx56Gq3zcQrFMypqgE7Lxt/+UuKI=
    ContentPropagator: 001191440300708461136T1XGW3
    PropagateID: 920cfa4af951d3edca35480aad9e0dd1_95d63557eebd11f1a20652540072b1e8
    ReservedCode2: gMv/QPPYphwA+Y+oheVb5LzDHUv67dBxq5A80oflXds+3MeeIqJnuwgfF9zMVOxqu2GGULDFMgWDW/sVekaWnnFYyqNNKhVP6lq52FKHp2szDvALI/FeNykVLhV8zSS0DPScsoK7XCYSoKV3ZcimCdZ2wMBTGUtvx56Gq3zcQrFMypqgE7Lxt/+UuKI=
---

# 執生 Let's Go — Flutter 雙端工程（iOS + Android）

一份 Dart 代碼，同時出 iOS 與 Android 兩個原生安裝包。無第三方依賴（不需要 `pod install` 額外拉庫），克隆即可編譯。

## 一、目錄

```
app_letsgo_flutter/
├── pubspec.yaml                      # 無第三方依賴，僅 flutter SDK
├── lib/main.dart                     # 全部代碼（token / 模型 / 重排引擎 / 4 個頁面）
├── android/app/src/main/AndroidManifest.xml   # 覆蓋用：權限 + label + 啟動模式
└── ios/Runner/Info.plist             # 覆蓋用：顯示名稱、定位授權文案、多語、方向
```

## 二、生成原生工程（只需一次）

Flutter 的原生工程目錄（`android/`、`ios/`）由腳手架生成，不入代碼庫。在空目錄執行：

```bash
# 1. 在乾淨目錄建腳手架
flutter create letsgo_tmp --platforms=ios,android --org mo.letsgo --project-name letsgo

# 2. 把本工程的三份檔案放進去（覆蓋）
copy letsgo_tmp\pubspec.yaml                     app_letsgo_flutter\pubspec.yaml
copy letsgo_tmp\android\app\src\main\AndroidManifest.xml  app_letsgo_flutter\android\app\src\main\AndroidManifest.xml
copy letsgo_tmp\ios\Runner\Info.plist            app_letsgo_flutter\ios\Runner\Info.plist
# 或反過來：把 lib\ 與 pubspec.yaml 放進 letsgo_tmp，再套用兩份平台配置

# 3. 拉依賴
cd app_letsgo_flutter
flutter pub get
```

若本機已有工程骨架，直接放 `lib/main.dart` + `pubspec.yaml`，再按上面兩份平台配置覆蓋即可。

## 三、跑起來

```bash
flutter devices                 # 確認模擬器／真機
flutter run -d <device-id>      # 調試
```

Android 模擬器（已在本文環境可用）：先在 Android Studio / Device Manager 開一個 API 34 以上的 AVD，或 `flutter emulators --launch <id>`。
iOS 模擬器需 macOS + Xcode：`open -a Simulator` 後 `flutter run`。

## 四、打包

```bash
# Android：AAB（上架 Google Play）
flutter build appbundle --release
# Android：APK（側載／內測）
flutter build apk --release --split-per-abi

# iOS：需 macOS + Xcode 帳號
flutter build ipa --release
# 產物：build/ios/ipa/*.ipa，用 Xcode Organizer 或 Transporter 上傳 App Store Connect
```

上架前兩件事：

1. **簽名**：Android 建 `android/key.properties` + keystore；iOS 在 Xcode 設 Team 與 Provisioning Profile。
2. **改 bundle id**：`--org` 已給 `mo.letsgo`，最終 id 為 `mo.letsgo.letsgo`，可在 `android/app/build.gradle` 與 Xcode 的 PRODUCT_BUNDLE_IDENTIFIER 統一改成 `mo.letsgo.app`。

## 五、代碼結構速查

| 區段 | 內容 |
| --- | --- |
| `Tok` | 設計 token（淺／深兩套色票、間距、圓角），與 PWA 版同一套 |
| `Place` / `kPlaces` | 10 個澳門點位（座標、停留、營業、人流 bias、是否跨海） |
| `AppState` | 全部狀態 + 重排引擎：`crowdFactor` `waitOf` `travelOf` `project` `scorePlan` `candidates` `replan` |
| `TodayPage` | 今日時間軸、總等候／步行統計、改道建議卡、鎖定 |
| `MapPage` | 自繪路線圖（`MapPainter`，不依賴地圖 SDK）、熱點圈、路線清單 |
| `PlacePage` | 單點等候曲線（`SparkPainter`）、同類替代、加入／移除行程 |
| `MePage` | 節奏、步行上限、自動重排、深色、必去點 |
| `HomePage` | 頂欄（時鐘／平台徽章／深色切換）+ 四欄底部導航 |

「實時」由 `HomePage` 的 `Timer.periodic(6 秒)` 推進 1 分鐘模擬；接真數據時只需把 `waitOf` / `crowdFactor` 換成 API 回傳值，其餘不動。

## 六、當前限制

- 尚未接後端，人流為本機模擬曲線（與 PWA 原型同一條公式）。
- 地圖是自繪示意圖，不是真實底圖；要真地圖可加 `flutter_map`（OSM）或 `google_maps_flutter`，`Place.x/y` 換成經緯度即可。
- 未做多語切換（PWA 版有繁中／英／葡三語），Flutter 版目前固定繁中。
*（内容由AI生成，仅供参考）*
