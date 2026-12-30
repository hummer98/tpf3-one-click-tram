# 版の番号と release の手順

## 版の番号

- 置き場所は、リポジトリの直下の `VERSION`（1 行、`MAJOR.MINOR.PATCH`）。手で書き換えない。`tools/release.py` が上げる。
- `mod.json` の `revision` と、`content/hummer_one_click_tram/access.lua` の `M.VERSION` は、版から決まる整数 `MAJOR * 10000 + MINOR * 100 + PATCH`（0.1.0 → 100）。`tools/release.py` が一緒に書き換え、食い違うとテストが落ちる。
- PATCH = 不具合の修正・文の直し、MINOR = 機能の追加・動き方の調整、MAJOR = 前の版で敷設した線路を引き継げない変更。

## CHANGELOG.md

英語。変更をコミットするときに、`## [Unreleased]` の下へ `### Added` / `### Changed` / `### Fixed` / `### Removed` の見出しで書く。`tools/release.py` がその節を `## [X.Y.Z] - YYYY-MM-DD` にし、上に空の `## [Unreleased]` を作る。その版の節が GitHub の release の本文になる。

## tools/release.py

前提: 作業ツリーがコミット済みで、`main` を checkout している。`luajit` と、GitHub に出すなら `gh` がある。ゲームが読んでいるフォルダ（`local/mods/` の下）では走らせない。コミットの作者は git の設定か `GIT_AUTHOR_*` / `GIT_COMMITTER_*`（このツールは何も設定しない）。

```sh
python3 tools/release.py 0.1.0 --dry-run      # 試す（何も書かない）
python3 tools/release.py 0.1.0                # 最初の release
python3 tools/release.py patch|minor|major    # 今の版から上げる
python3 tools/release.py ... --local-only     # タグと zip まで（GitHub には出さない）
python3 tools/release.py --github-only        # HEAD のタグの書き出し・push・GitHub release だけ
```

1. 版と `CHANGELOG.md` を書き、`tools/package.py` と同じ確認（JSON、表紙、公開しない語、`tests/run_tests.lua`、ツールのテスト）をする。落ちたら全部戻して止まる。
2. コミット `Release vX.Y.Z`、注釈付きタグ `vX.Y.Z`、`dist/hummer_one_click_tram-vX.Y.Z.zip`。zip に入るのは `mod.json`・`strings.json`・`content/`・`_metadata/` だけ。
3. リモート `github` があれば、公開物をブランチ `public` に 1 コミットで書き出し、それを GitHub の `master` に push し、`gh release create` で zip を付けて出す。無ければ、しなかったコマンドを出して止まる。

push か `gh` が失敗したときは、原因を直してから、HEAD がタグのコミットにある状態で `--github-only` を走らせる。

## 公開のリポジトリ（ブランチ public）

- 開発のブランチと手元のタグは push しない（`git push --tags` も使わない）。GitHub のタグは、公開のコミットの上に `gh` が作る。取り込むときは `git fetch --no-tags github`。
- 公開するパスは `tools/export_public.py` の `PUBLIC_PATHS` の 1 か所。並んでいないファイルは公開されない。`python3 tools/export_public.py --check` で、一覧と、公開しない語が無いことを確認できる。

## 最初の公開（0.1.0）

1. リモートを足す: `git remote add github git@github.com:hummer98/tpf3-one-click-tram.git`（リポジトリは空で作っておく）。
2. `python3 tools/release.py 0.1.0 --dry-run`、続けて `python3 tools/release.py 0.1.0`。mod.io に上がるのを見てから GitHub に出すなら `--local-only` で出し、あとで `--github-only`。作者は環境変数で `hummer` を指定する（`GIT_AUTHOR_NAME`・`GIT_AUTHOR_EMAIL`・`GIT_COMMITTER_NAME`・`GIT_COMMITTER_EMAIL`。指定しないと git の設定の名前で公開される）。
3. ゲームを止め、`local/mods/hummer_one_click_tram_1` に開発用の clone から `git pull --ff-only <開発用の clone> main`。
4. そのフォルダで `python3 tools/stage.py --first-upload`（mod.io のページがまだ無いときだけ付ける）。
5. ゲームの MOD hub からアップロードする。ページの説明文は `docs/modio_description.md`。ギャラリーの絵は 16:9 で作る（縦長の絵は、ページで上下が切れる）。
6. 下の MOD ID を書く。

## 概要の長さ（版を切る前に見る）

概要（`_metadata/modinfo.json` の summary）は 250 **バイト**以内にしてコミットしておく。ゲームから概要も上げると、超えた分が切れる。超えていると、`tools/package.py`（`tools/release.py` も同じ確認を通る）とテストが止まる。日本語は 1 文字が 3 バイト。変えたら、`docs/modio_description.md` の Summary も同じ文にする。

## 更新

1. 概要を変えたなら、上の「概要の長さ」を見る。`python3 tools/release.py patch`（または minor / major / X.Y.Z）。作者の環境変数は「最初の公開」の 2 と同じ。
2. ゲームを止めて `local/mods/` へ取り込み、`python3 tools/stage.py`（`--first-upload` は付けない）。revision がアップロード済みより大きくないと止まる。
3. ゲームの MOD hub で Revalidate と Update。変更の欄にはその版の節を写す。

## mod.io の MOD ID の控え

- MOD ID: 6635513（<https://mod.io/g/transportfever3/m/one-click-tram-tracks-for-industries>）
- ゲームは、これをステージングのコピーの `_metadata/mod.io_fileid.txt` に書く。`stage.py` が置き直しのたびに引き継ぐ。リポジトリには入れない（zip に入ってしまうため）。無いままアップロードすると 2 つ目のページができるので、消えたときは、前に上げたステージングのコピーをフォルダごと戻す。それも無ければ、前の版の `mod.json` と、上の番号を書いた `_metadata/mod.io_fileid.txt` を置く（`stage.py` は前の版の revision も読むので、番号のファイルだけでは止まる）。`staging_area` に置くフォルダの名前は `hummer_one_click_tram_1` にする。

## 文書だけを GitHub に出す（版を上げない）

コミットしてから、作者の環境変数を付けて `python3 tools/export_public.py --message "<何を直したか>"`、続けて `git push github public:master`。`release.py --github-only` は、HEAD がタグのコミットでないと止まるので使えない。
