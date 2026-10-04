# TestFlight 配布前の準備と確認方法

確認日：2026年10月4日。対象は `3a8d74d` のソースと、その後のローカル準備差分。Apple のアカウント・契約、署名済み配布パッケージ、TestFlight での実機動作は、この記録だけで確認済みとは扱わない。

## 署名とプラットフォーム設定

アプリターゲットに直接指定した `DEVELOPMENT_TEAM` は、プロジェクトの `Configs/Signing.xcconfig` より優先される。ローカルの Team を反映させるには、ターゲットで `$(inherited)` を使い、Git 管理外の `Configs/Signing.local.xcconfig` に Team を設定する。Xcode で実効値を確認する。新しいローカル xcconfig を外部から作成した直後は、プロジェクトを開き直してから確認する。

配布対象の最低 OS は、macOS 26.5、iOS／iPadOS 27.0 として準備した。Music Understanding の音楽解析は OS 27 以降に限られる。最低 OS は最終 Archive の `LSMinimumSystemVersion`／`MinimumOSVersion` と照合する。macOS の著作権表示はソースの MIT 表記に合わせ、アプリカテゴリを Music に設定した。

## Privacy Manifest とプライバシーポリシー

アプリ本体の API 使用を調べ、UserDefaults は `CA92.1`、システム起動時間は `35F9.1`、ファイル日時は表示・アプリ管理ファイル・ユーザー選択ファイルの用途に応じて `DDA9.1`、`C617.1`、`3B52.1` を申告する。Manifest を置くだけでは同梱の証明にならないため、実際のアプリのリソースから読み出して元ファイルと比較する。[Apple の承認理由](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)

依存 SDK 自身の申告は別に確認する。解決済みの SFBAudioEngine 0.14.0 は `fstat`／`mach_absolute_time`、CXXMonkeysAudio 12.13.0 は `stat` を使用し、確認したパッケージには manifest がない。アプリ本体の申告を SDK の申告の代わりにしない。SDK 側の申告、最終リソース、Organizer の Privacy Report と Validate の結果をそろえる。[Manifest の追加](https://developer.apple.com/documentation/bundleresources/adding-a-privacy-manifest-to-your-app-or-third-party-sdk)

日英のポリシー原稿と、設定から読めるオフライン表示を準備した。曲の削除はアプリ管理用のコピーと曲情報を対象とするが、音楽解析キャッシュ・音量測定結果・設定まで一括削除する操作ではない。TestFlight によるクラッシュ・利用情報の共有も、アプリ独自のメディア送信とは分けて説明する。外部審査前に原稿を確認して公開 URL を用意する。[TestFlight とプライバシー](https://www.apple.com/legal/privacy/data/en/test-flight/)

## 実際のバイナリと配布条件

固定した全23パッケージの revision を解決済みキャッシュと照合した。新たに24件のライセンス文書を準備したが、文書の同梱だけで LGPL／MPL の条件が完了するとは判断しない。実際に配るバイナリと一致するソース、パッチ、ビルド手順、利用者への告知、改変・再リンクに関する提供方法をそろえる。特に tta-cpp は LGPL 3 であり、署名付き配布方法に対して条件を検討する。[FFmpeg の配布条件](https://ffmpeg.org/legal.html)、[固定した tta-cpp のライセンス](https://github.com/sbooth/tta-cpp-binary-xcframework/blob/b68cf8a127936434cae93aa2c613d4b47eb34de4/LICENSE.txt)

FFmpegBuild 3.6.0 の macOS／iOS バイナリでは、AES、DES、RC4 等の関数を確認した。ビルド設定の `--disable-network` やアプリ本体の SHA256 使用だけでは、含まれる暗号化処理を分類できない。関数の存在は非免除という結論にも直結しないため、配布地域・用途・SDK の情報を使って輸出申告を確定してから `ITSAppUsesNonExemptEncryption` を設定する。[Apple の輸出コンプライアンス](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/)

macOS の Music の SDEF は `com.apple.Music.library.read` を公開し、既存の scripting-targets はこれと一致する。一時例外を外せるかは、署名済み Sandbox アプリで Music の起動・一致曲・空ライブラリ・許可・拒否を試して判断する。現在は例外を維持し、読み取る項目と操作を審査メモに記載した。外部 LAME のパスに実行ファイルがあることも、Sandbox 下での MP3 変換成功を保証しないため、配布版とクリーンな Mac で別に確認する。

## 成果物で確認する項目

今回の署名前 Release Archive は macOS／iOS とも作成に成功した。本体と19 framework のアーキテクチャ、アプリ dSYM、日英リソース、manifest、新旧ライセンス文書の同梱と内容一致、quarantine の不在を確認した。macOS の既存 LocalizationTests は6件成功し、追加した設定画面は日英で開く・スクロール・戻る・閉じる操作を手動確認した。変更ファイルの strict lint は成功した。iOS の画面操作、実機、署名後の Validate／Upload は未実施である。

- macOS の本体と全 framework に arm64／x86_64、iOS に arm64 が含まれること。
- Bundle ID、Version／Build、最低 OS、macOS の著作権・カテゴリ、iOS の不透明な1024pxアイコン。
- Privacy Manifest、日英リソース、追加・既存のライセンスとフォントの告知、アプリ dSYM。
- macOS の本体・組み込み framework を含む全ファイルに quarantine が残らないこと。
- 配布署名後の `embedded.provisionprofile`／`embedded.mobileprovision`。署名前の検証用 Archive はアップロード用として扱わない。

新規インストール時はライブラリが空なので、ログイン不要の審査サンプル URL と取り込み手順を用意する。準備した合成 WAV／M4A／MP4 は取り込み・再生・シーク用で、音楽の KEY／BPM 精度を評価する素材ではない。
