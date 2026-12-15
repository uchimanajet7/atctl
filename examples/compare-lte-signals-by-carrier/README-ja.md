# SORACOM Onyxで4Gの電波をキャリア別に比較する

[English](README.md) · [atctlに戻る](../../README-ja.md)

設置予定の場所で、使いたい時間帯にどのキャリアの電波が強く、安定して届くかを調べます。
MacでOnyxの走査結果をJSONに記録し、ブラウザーで比較します。
キャリアを切り替えたり固定したりする操作はありません。

## まずはモデムなしで試す

1. [atctlのソース一式](https://github.com/uchimanajet7/atctl)を取得します。
   GitHubの「Code」からダウンロードした場合は展開します。
2. Finderで `examples/compare-lte-signals-by-carrier/` を開き、
   [compare-lte-signals.html](compare-lte-signals.html) をJavaScriptが有効なブラウザーで開きます。
3. 同じ場所にある [sample-data](sample-data/) フォルダーを画面の枠にドロップします。
   「記録を開く」からフォルダーを選ぶか、3つのJSONをまとめて選んでも同じ結果になります。
   ブラウザーが確認を求めたら、選択したフォルダー名を確認して続けます。

表示は日本語です。比較はブラウザー内で完結します。サーバーの起動、atctlやNode.jsの
インストール、SIM契約は不要です。付属のデータはすべて架空です。

**最初はAlphaだけが表示されます。** 事業者一覧が1件あると、照会時に利用可能または
登録中だったネットワークが選ばれます。「比較するネットワーク」を切り替えて比べてください。

| 比較するネットワーク | 比較表 | グラフの点 | 元データ |
|---|---:|---:|---:|
| 照会時に利用可能または登録中 | 1行 | 2点 | 4行 |
| 選んだ事業者一覧にあるすべての4Gネットワーク（禁止・不明を含む） | 2行 | 4点 | 6行 |
| 測定で見つかったすべて | 3行 | 6点 | 8行 |

Alphaの強さの中央値は−86 dBmです。Betaは−75 dBmでも事業者一覧では「禁止」です。
Gammaは測定で見つかりましたが一覧にはありません。この違いは「事業者一覧の照会結果」で
確認できます。

## 自分の場所で測る

### 準備

- Apple Silicon搭載Mac、macOS 12以降、ターミナルのzsh、SORACOM Onyx（Quectel EG25-G）、
  LTEに登録できるSIMを使います。利用する回線の初期設定を済ませてください。
- スクリプトは同じリポジトリの[Quectelプリセット](../presets/quectel.toml)と、
  定期通信を選んだときだけ[SORACOM Sequence](../sequences/soracom.toml)を読み込みます。
  フォルダー構成を保ち、書き込み可能な場所で使用してください。
- 実行前に定義と[承認の条件](../../docs/SAFETY.md#direct-send-policy)を確認してください。
  スクリプトは操作を照合し、走査や設定の一部を `--yes --allow-unknown` で承認します。
  各操作でatctlの入力確認は出ません。再起動には別途確認があります。

ターミナルに `cd ` と空白まで入力し、Finderからリポジトリ直下のフォルダー
（`Cargo.toml` と `examples` がある場所）をドラッグしてReturnを押します。
atctlが未導入なら[インストールガイド](../../docs/INSTALL.md)に従います。

```zsh
brew install uchimanajet7/atctl/atctl
```

定期通信には分割された応答を最後まで取得できる版が必要です。配布版に必要な変更が
含まれていない場合は、[ビルド環境](../../docs/DEVELOPMENT.md#required-tools-and-libraries)を
用意して次の2行で同じソースのatctlを使用します。

```zsh
cargo build --locked && export PATH="$PWD/target/debug:$PATH"
command -v atctl
```

SIMを入れたOnyxを接続します。MacがUSB接続の許可を求めたら機器名を確認してください。
同じモデムで通信中のアプリは終了し、LTEの待受に戻るまで待ちます。

```zsh
atctl --version
atctl devices
```

Quectelの `EG25-G` が1台なら自動選択されます。複数台ある場合や前回とUSB番号が
変わった場合は、対象を確認し、以下の各スクリプトの末尾に `--bus 番号 --address 番号` を付けます。
[USB機器が見つからない場合](../../docs/TROUBLESHOOTING.md#usb-modem-is-not-visible-in-the-usb-tree)

### 1回測定する

リポジトリ直下から同じターミナルで実行します。この例ではリポジトリの隣に
`measurements/site-a` を作成します。地点ごとに保存先を変えてください。
フォルダー名が地点名になるため、住所や個人名は避けてください。

```zsh
records="$PWD/../measurements/site-a"
cd examples/compare-lte-signals-by-carrier
./record-lte-signals --output-dir "$records"
```

モデムの応答、機種、無線方式が自動（`nwscanmode=0`）、待受中（`NOCONN`）であることを確認します。
必要に応じて4G全バンドの走査を指定し、開始時に1回RSSI出力を有効にします。
終了時には設定を戻しません。[走査設定とRSSI](../../docs/PRESETS.md#include-rssi-in-quectel-lte-scans)

保存先とセル行数が表示されたら、比較画面で記録フォルダーを開きます。
サンプルを開いている場合は、先に「読み込んだ記録を確認・解除」から「すべて外す」を選びます。
測定1回では各ネットワークが点で表示されます。
追加測定後は同じフォルダーをもう一度読み込んでください。

### 定期測定する

同じターミナルで実行します。以下は5分間隔、30分間の例です。開始時から終了時まで
測定を7回予定します。秒数は変更できます。中止するときはControl + Cを押します。

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 300 --duration-seconds 1800
```

次の測定時刻と終了予定が表示されます。最後の応答を待つ間は終了予定を過ぎることがあります。
3本のスクリプトは実行中だけ `caffeinate -di` で画面の自動消灯と本体の
アイドルスリープを抑止します。MacBookの蓋は開けておいてください。

### SIMで候補を絞る場合

測定を終えてから同じ保存先で実行します。SIM交換後は改めて取得してください。

```zsh
./record-operator-list --output-dir "$records"
```

一覧を測定と一緒に開きます。複数の一覧がある場合は使用する照会を選びます。
この照会は表示の絞り込みにだけ使います。測定だけを開くと、観測した全ネットワークを比較できます。

## ターミナルの表示を読む

3本とも時刻と操作の目的に続けて、照合したATコマンドを括弧内に表示します。
これはスクリプトが行う操作です。自分でATコマンドを入力する必要はありません。
開始の案内に続く結果を確認してください。以下は単発測定の表示例の抜粋です。

```text
11:59:29  走査範囲を4G全バンドに設定します（AT+QOPSCFG="scancontrol",2）。
11:59:29  走査範囲を再確認します（AT+QOPSCFG="scancontrol"）。
11:59:29  無線方式を再確認します（AT+QCFG="nwscanmode"）。
11:59:29  待受状態を再確認します（AT+QENG="servingcell"）。
11:59:29  4GセルのRSSI出力を有効にします（AT+QOPSCFG="displayrssi",1）。
11:59:29  測定準備完了　4G全バンド・RSSI出力設定済み・待受中
11:59:30  4Gセルを走査します（AT+QOPS）。
11:59:58  電波測定成功　PLMN 10 件　4Gセル 38 行　RSSI 38/38 行　走査から保存まで 28 秒
```

走査範囲が設定済みなら「変更はありません」と表示し、範囲の書き込みを省きます。
RSSIの設定完了後、実際に値が得られた行数を「RSSI 取得行数/全セル行数」で確認します。
定期測定の2回目以降は測定回と再確認の案内を表示し、照合したコマンドをまとめて示します。

| 操作 | ATコマンド | 確認する内容 |
|---|---|---|
| 共通の機器確認 | `AT`、`AT+CGMM` | モデム応答と機種 |
| 走査前の確認 | `AT+QOPSCFG="scancontrol"`、`AT+QCFG="nwscanmode"`、`AT+QENG="servingcell"` | 走査範囲、無線方式、待受状態 |
| 4G走査設定 | `AT+QOPSCFG="scancontrol",2` | 必要な場合だけ設定し、読み返す |
| RSSI出力設定 | `AT+QOPSCFG="displayrssi",1` | 測定開始時に1回設定 |
| 電波測定 | `AT+QOPS` | ネットワーク数、セル数、RSSIの取得行数 |
| SIM確認 | `AT+CPIN?`、`AT+QCCID` | SIMの準備状態と識別情報の応答。番号は表示しない |
| 事業者一覧 | `AT+COPS=?` | 通信方式別の行数と保存先 |
| 再起動 | `AT+CFUN=1,1` | 確認後に要求。受付、USB切断、再検出を順に確認。LTE復帰は別途確認 |

引数や表示の見方は各スクリプトの `--help` で確認できます。
`--progress plain` では残り時間や経過時間の毎秒更新を止め、結果は行単位で残します。
`NO_COLOR=1` でも成功・欠測・失敗を文字で判断できます。

## 結果を読む・保存する

1. 地点と「期間・時間帯」を選び、正常に測定できた回数と各ネットワークの観測回数を確認します。
2. ネットワークコード（PLMN）ごとに、各回で利用制限のないセル（CBA=0）の最大RSRPを
   代表値とします。中央値に加え、最も弱い時刻やRSRQも比較します。強さが同じ場合は
   該当セルのRSRQの中央値を使います。RSSIは元データで確認できます。
3. 「同じ測定で2つのネットワークを比べる」で共通の測定回に絞ります。
   「周波数帯別の比較」でバンドを確認し、グラフの点を選ぶと該当するセル行を確認できます。
4. 比較表、周波数帯別の比較、事業者一覧、元データの各表からCSV・TSV・JSONを保存できます。

電波の強さや品質だけでは接続の可否や通信速度は分かりません。
記録先の日付別フォルダーに `lte-scan-*.json`、`operator-scan-*.json`、
未実行や結果不明の `lte-gap-*.json` が保存されます。`collection-events.log` には
実行経過、`atctl/` にはマスク済みの履歴とログが残ります。地点名、セルID、ファイルパスなどを
含むため、記録を共有する前に内容を確認してください。

## 測定中に通信も行う場合

既定では定期通信を行いません。定期測定に限り、次のうち1つだけを追加できます。
OnyxのSIMで通信し、必要時はPDPコンテキスト1を有効化します。通信料が発生することがあります。

| 引数 | 実行内容 |
|---|---|
| `--ping-interval-seconds` | `pong.soracom.io` へ毎回4要求 |
| `--ntp-interval-seconds` | `100.127.0.123` から時刻を取得。モデムの時計は変更しない |
| `--dns-interval-seconds` | キャッシュ設定を照会し、`ntp.soracom.io` を名前解決 |
| `--tcp-interval-seconds` | [SORACOM Unified Endpoint](https://users.soracom.io/ja-jp/docs/unified-endpoint/entry-points/) の `unified.soracom.io:23080` に連番入りのJSONを送信 |

例えば開始18分後にNTPを1回実行します。

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 300 --duration-seconds 1800 --ntp-interval-seconds 1080
```

TCPを選ぶ場合は次の例だけを実行します。30分間の測定中、開始12分後と24分後に送信する例です。
SIMグループで有効なサービスにも届くため、先に[転送先](https://users.soracom.io/ja-jp/docs/unified-endpoint/feature/)を確認してください。

```zsh
./record-lte-signals --output-dir "$records" \
  --interval-seconds 300 --duration-seconds 1800 --tcp-interval-seconds 720
```

スクリプトが `{"atctl_lte_seq":1}`、`{"atctl_lte_seq":2}` の順に
[`soracom-unified-endpoint-tcp-send-check`](../sequences/soracom.toml) に本文を渡します。
UTF-8のJSONに末尾の改行、測定値、SIM識別情報は含めません。連番は起動ごとに1から始まり、
TCP送信を試みるたびに1ずつ増えます。走査や確認応答の再照会では増えません。
端末と `collection-events.log` で送信番号とTCPの確認応答を確認できます。
確認応答の取得とソケットの切断を含む全手順が成功したときに、TCP通信を成功とします。
転送先での処理結果は各サービスで確認してください。

初回通信は指定間隔の経過後です。同時刻なら走査を優先し、終了時刻以降は送信を始めません。
端末には方式と宛先を先に表示し、通信後に結果と「使用コマンド」を表示します。
マスク済みの実行記録にあるコマンド名を初出順に示します。再照会はまとめ、本文は表示しません。
共通の `AT+QIACT?` に加え、PDPの有効化を行った場合だけ `AT+QIACT=1` が表示されます。

| 通信 | 主なATコマンド | 確認する内容 |
|---|---|---|
| PING | `AT+QPING` | 送信数・受信数・損失数 |
| NTP | `AT+QNTP` | 取得時刻。モデムの時計は変更しない |
| DNS | `AT+QICFG="dns/cache"`、`AT+QIDNSGIP` | 事前にキャッシュ設定を照会し、解決した件数とTTLを表示 |
| TCP | `AT+QIOPEN`、`AT+QISEND`、`AT+QIRD`、`AT+QICLOSE` | 送信番号、確認応答、バイト数 |

通信結果の表示例です。

```text
12:30:08  TCP確認応答を受信しました　送信番号 1　19 バイト
12:30:08  使用コマンド　AT+QIACT?　AT+QIOPEN　AT+QISEND　AT+QIRD　AT+QICLOSE
```

「完了未確認」の場合、コマンドの記録だけでは送信の成否は分かりません。
DNSはキャッシュから解決できる場合があります。他の通信がなく実際の通信間隔が
[無通信タイマー](https://support.soracom.io/hc/en-us/articles/58765553358489-Will-My-IoT-SIM-Session-Timeout-After-a-Certain-Amount-of-Time)
以上になると、切断の予防に間に合わないことがあります。
通信の結果はログで確認します。走査に別の通信の応答が混ざった場合は結果不明として停止します。

## 測定値を取得できない場合

例えば待受の再確認で停止したときは、失敗箇所とその回の走査が未実行であることを確認できます。

```text
12:35:00  待受状態を確認できません（AT+QENG="servingcell"）。通信を終了し、登録が安定してから再開してください。　マスク済みログ /path/to/records/atctl/logs
```

| 表示 | 意味 |
|---|---|
| 欠測 | 走査の応答に4Gセルの測定値がなかった。比較画面では「セル応答なし」 |
| 失敗・タイムアウト | 走査でエラーが発生した、または応答が期限内にそろわなかった。比較画面では「エラー」「タイムアウト」を別々に集計 |
| 未実行 | 走査前の条件や時刻の都合で、その回は走査しなかった |
| 結果不明 | 応答を走査に照合できなかった。通信の応答が混在した場合も含む |

`AT+QOPS` が `OK` だけを返した回は欠測です。0 dBmとして集計しません。
定期測定では既定で1回の欠測応答で停止します。保存済みの記録は残ります。
`collection-events.log` と `atctl/logs/` で待受状態や設定、エラーを確認してください。
自動再起動は行いません。

手動で再起動する場合は測定を止めて次を実行します。通信が一時的に切れます。

```zsh
./restart-modem --output-dir "$records"
```

対象を確認し、`[y/N]` で `y` または `yes` を入力すると1回再起動します。
空のままReturnまたは `n` で取り消せます。USB再検出後に待受へ戻ったら、単発測定で確認します。

## その他のオプション

| 指定 | 用途 |
|---|---|
| `--stop-after-empty 回数` | 定期測定で `OK` だけの応答が連続したときの停止回数。既定1 |
| `--progress plain` | 3本共通。毎秒の表示更新を止める。既定は `auto` |
| `NO_COLOR=1` | コマンドの先頭に付けて端末の色分けを無効化 |
| `--interface 番号 --bulk-in 0xNN --bulk-out 0xNN` | 3本共通。通常はinterface 2のUSB記述子を使用。変更時は3つを一緒に指定 |
| `--help` | 各スクリプトの使い方を表示 |

秒数と停止回数は正の整数です。`--interval-seconds` と `--duration-seconds` は一緒に指定します。

## 参考資料

- [Quectel AT Commands Manual 6.14～6.15節の走査設定と応答](https://forums.quectel.com/uploads/short-url/w8Y0o7voqL5apyCaZtpszM0up1D.pdf#page=98)
- [3GPP TS 36.214 電波の測定値](https://www.etsi.org/deliver/etsi_ts/136200_136299/136214/15.05.00_60/ts_136214v150500p.pdf#page=11)
- [3GPP TS 36.101 周波数帯とチャネル](https://www.etsi.org/deliver/etsi_ts/136100_136199/136101/18.09.00_60/ts_136101v180900p.pdf#page=194)
- [SORACOMの通信先](https://users.soracom.io/ja-jp/docs/air/endpoints/) · [事業者一覧](https://docs.soracom.io/en/developers/at-commands#operator-selection)
