# CLAUDE.md

このファイルは、このリポジトリで作業する際にClaude Code (claude.ai/code) が参照するガイドです。

## 概要

このワークスペースには、ブラウザで動く小さなプロトタイプゲームと、それらをモバイル移植したものが置かれています。各ゲームはまず単一の自己完結型HTMLファイル（インラインCSS/JS、ビルド不要、外部リソース参照なし）として作られ、その後2つのパターンのいずれかでインストール可能なAndroid/iOSアプリに変換されます（詳細は下記「プロトタイプのモバイル移植」参照）。

## リポジトリ構成

- `game/` — 落ちモノパズル。単一の`index.html`のみ。ブラウザで直接開けば動作確認できる。ビルド不要。
- `Game2/` — AIホッケー。同じく単一HTMLファイルのプロトタイプ。これはブラウザ版オリジナルであり、`ai_hockey_flutter/`はこのファイルをラップしたものではなく、独立したネイティブ書き直し版。
- `ai_hockey_flutter/` — Game2プロトタイプのネイティブFlutter移植版（アーキテクチャは下記参照）。
- `puzzle_flutter/` — `game/index.html`をそのままFlutterのWebViewでラップしたもの（パズルのHTMLはFlutterアセットとしてバンドルされ、そのままロードされる。ゲームロジックはJS側にある）。
- `.devcontainer/devcontainer.json` — 最小構成。`mcr.microsoft.com/devcontainers/base:ubuntu24.04`をイメージに指定しているのみで、features/postCreateCommandは未設定。

## プロトタイプのモバイル移植

このリポジトリでは2つのパターンが使われている。工数とネイティブ感のトレードオフで選ぶ。

1. **ネイティブ書き直し**（`ai_hockey_flutter`）: ゲームロジックをDartに移植する方式。描画は`CustomPainter`（`lib/hockey_game.dart`内の`RinkPainter`）で、`_HockeyGameState._onTick`にある`Ticker`ベースのゲームループで駆動している。ゲーム定数は`HockeyConstants`にまとまっている。音声は`lib/sound.dart`（`audioplayers`パッケージ）経由。工数は大きいが、フルネイティブの性能が出せ、WebViewのオーバーヘッドもない。
2. **WebViewラップ**（`puzzle_flutter`）: 自己完結型のHTMLを`assets/game/index.html`にコピーし、`pubspec.yaml`の`flutter: assets:`に追加した上で、`WebViewController().loadFlutterAsset('assets/game/index.html')`でロードする（`lib/main.dart`参照）。この方式がきれいに機能するのは、元のHTMLが外部リソースを参照していない場合のみ。事前に`grep -nE 'src=|href=|fetch\(|\.mp3|\.png|\.jpg' game/index.html`で確認すること。該当があれば、そのファイルもHTMLと一緒に`assets/`配下にコピーする必要がある。

## コマンド

各Flutterプロジェクトのディレクトリ内（`ai_hockey_flutter/`または`puzzle_flutter/`）で実行する。

- `flutter pub get` — 依存関係のインストール・更新
- `flutter run -d <device-id>` — 接続中のデバイス/シミュレータで実行（`flutter devices`で一覧確認）
- `flutter build apk --release` — 単一の汎用APK。通常40MB超になる
- `flutter build apk --release --split-per-abi` — ABIごとのAPK（`arm64-v8a`、`armeabi-v7a`、`x86_64`）を生成。各12〜17MB程度。APKをファイルとして送付する必要がある場合はこちらを使う（アップロード上限30MBがあるため）。`arm64-v8a`版でほぼ全ての現行Androidスマホをカバーできる
- `flutter test` — `test/`配下のウィジェットテストを実行
- `flutter analyze` — 静的解析

## ツールチェーン環境（このマシン固有）

- Android SDKは`brew install --cask android-commandlinetools`で`/opt/homebrew/share/android-commandlinetools`にインストール済み（Android Studioデフォルトの`~/Library/Android/sdk`ではない）。Flutterは`flutter config --android-sdk`でこちらを参照するよう設定済みなので、Android Studio付属のSDKを別途入れ直す必要はない。
- 単体のJDKはインストールされていない。`sdkmanager`/Gradleは、Android Studio付属のJBR（`/Applications/Android Studio.app/Contents/jbr/Contents/Home`）を`JAVA_HOME`として使用している。
- 各FlutterプロジェクトのXcodeプロジェクト（`ios/Runner.xcodeproj`）は、初回署名時にXcodeが自動で`DEVELOPMENT_TEAM`を割り当てる。`ai_hockey_flutter`と`puzzle_flutter`では**異なるチームID**になっている（このXcodeには複数のApple IDが登録されているため）。あるプロジェクトの署名チームが他のプロジェクトにもそのまま使えると考えないこと。プロジェクトごとにSigning & Capabilitiesで確認・設定する。
- `claude` CLI本体は`~/.local/bin/claude`にある。`~/.local/bin`が`PATH`に通っている必要がある（`~/.bash_profile`に追加済み）。

## 実機の癖: iPad「TabletSA」（iOS 16.7.15、iPad6,11）

- `xcrun devicectl list devices` / `device info details` では、USBで正しく接続・信頼済みの状態でも`pairingState: unsupported`、`tunnelState: unavailable`と表示される。これはこのiOS 16端末とかなり新しいXcodeの組み合わせでは想定内の表示であり、それ自体は何かが壊れているサインではない。
- `flutter run -d <id>`（デバッグ・`--release`いずれも）は、直前にXcodeからの実行が成功していても`Could not run build/ios/iphoneos/Runner.app on <id> ... Try launching Xcode and selecting "Product > Run"`というエラーで安定して失敗する。対処法: `ios/Runner.xcworkspace`をXcodeで開き、▶ Runボタンを一度押す（どの構成でもよい）。これで`devicectl`側に必要な何かが再確立され、その後CLIからの`flutter run`が使えるようになる。ペアリング状態は保持されないため、物理的な再接続・ケーブル挿し直しのたびにこれをやり直す必要がある。
- iOS 14以降、デバッグビルドはホーム画面のアイコンから起動できない（「debug mode Flutter apps can only be launched from Flutter tooling...」というメッセージは仕様であり、バグではない）。ホーム画面から起動可能なビルドが必要な場合は、Xcodeのスキームの実行構成をReleaseに切り替え（`Product > Scheme > Edit Scheme... > Run > Info > Build Configuration`）、Xcodeから実行する。作業後は通常の開発に戻すためDebugに戻すこと（Releaseモードではホットリロードが使えない）。
