# 学習記録アプリ（study_log）

エンジニア向けの学習記録モバイルアプリの初期版（Flutter / iOS・Android）。
仕様は親フォルダの `学習記録アプリ_概要・設計・実装プロンプト.md` を参照してください。

## 画面

| 画面 | 内容 |
| --- | --- |
| ホーム | 今週の学習時間と教材別内訳、直近の記録、「記録を追加」 |
| 学習記録（追加・編集） | 日付・教材・分数（1〜1,440）・目標・メモ。編集画面から削除。教材をその場で追加可能 |
| 学習履歴 | 全記録を日付ごとに表示。タップで編集・削除 |
| 学習推移 | 期間合計 → 日/週/月 → 前後移動 → 絞り込み（ボトムシート）→ 積み上げ棒グラフ → 内訳表 |
| 教材・活動 | 登録・編集（名前・色）・アーカイブ／戻す |
| 目標 | 進行中／達成の一覧、追加・編集・削除、詳細で関連記録と達成・再開 |

下部ナビゲーションは「ホーム」「学習推移」「目標」。教材・活動の管理はホーム右上と入力画面から開けます。

## 構成

```
lib/
  models/      データ（教材・目標・学習記録）
  logic/       集計（期間計算・積み上げ集計）、入力検証、日付処理 ※Flutter非依存
  data/        SQLite（スキーマバージョンとマイグレーション）、リポジトリ
  state/       AppState（保存成功後に画面を更新）
  ui/          画面とウィジェット（グラフは CustomPainter で自作）
test/          集計・検証・SQLite・ウィジェットのテスト
```

- グラフ・内訳表・期間合計は同じ `aggregate()` の結果を使います。
- スキーマを変えるときは `lib/data/database.dart` の `schemaVersion` を上げ、`schemaMigrations` に変更文を追加します（既存データは保持されます）。
- 個人目標は `goalTemplateId` を持ち、将来の共通目標と関連づけられます。

## 起動・確認

```sh
flutter pub get
flutter analyze
flutter test
flutter run          # 接続した端末・エミュレーターで起動
flutter build apk --debug
```

### この PC（Windows）でビルドするときの注意

開発時に次の3点が問題になりました。

1. **パスに日本語を含む**: AGP のパスチェックは `android/gradle.properties` の `android.overridePathCheck=true` で回避しています。ただし Flutter 3.10 のシェーダーコンパイラ（impellerc）が日本語パスで異常終了するため、`flutter build` / `flutter run` は **ASCII だけのパスから**実行してください。例: `mklink /J C:\dev\study_log "<このフォルダ>"` でジャンクションを作り、そこで実行する。
2. **JDK**: Gradle 7.5 は Java 21 に対応していません。Android Studio 付属の JDK 17 を使ってください（`JAVA_HOME=C:\Program Files\Android\Android Studio\jbr`）。
3. **Norton の SSL スキャン**: Gradle のダウンロードが証明書エラーになります。Norton のルート証明書を追加した cacerts を用意し、`JAVA_TOOL_OPTIONS=-Djavax.net.ssl.trustStore=<cacerts> -Djavax.net.ssl.trustStorePassword=changeit` を設定して実行します。

iOS のビルド（`flutter build ios --simulator`）には macOS と Xcode が必要です。
