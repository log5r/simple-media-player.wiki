# iPhone 実機への Release ビルドのインストール

`./install-ios.sh` は Xcode の `Release` 構成でビルドした `.app` を、選択した iPhone に `xcrun devicectl device install app` でインストールする。署名には Xcode の自動署名と、選択した iPhone を含む開発用プロビジョニングプロファイルを使用する。Team ID は [README の手順](https://github.com/log5r/simple-media-player/blob/main/README.ja.md#コード署名)に従い、`Configs/Signing.local.xcconfig` に設定する。スクリプトはプロジェクトと同じ `Configs/Signing.xcconfig` を `-xcconfig` で渡す。

Xcode 27.2（27B52）では、Wi-Fi でペアリングした iPhone の接続情報が `disconnected` でも、`devicectl list devices` の `State` 列では `available (paired)` になり、Xcode のビルド先に指定できた。接続の判定には一覧の `State` を使い、`properties.hardware` の `reality` と `deviceType` で iPhone 実機に絞る。JSON から得た同じ UDID をビルド先とインストール先に渡す。

2026年12月2日に接続中の iPhone を指定して署名付きビルドを実行し、`embedded.mobileprovision`、`codesign --verify --strict` の成功、`DTPlatformName=iphoneos`、`MinimumOSVersion=27.0` を確認した。端末の選択、ビルド失敗時の中止、インストール失敗時の終了コードはコマンドの模擬実行で確認した。実機への書き込みとアプリの起動は未実施。
