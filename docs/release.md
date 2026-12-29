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
2. `python3 tools/release.py 0.1.0 --dry-run`、続けて `python3 tools/release.py 0.1.0`。mod.io に上がるのを見てから GitHub に出すなら `--local-only` で出し、あとで `--github-only`。
3. ゲームを止め、`local/mods/hummer_one_click_tram_1` に開発用の clone から `git pull --ff-only <開発用の clone> main`。
4. そのフォルダで `python3 tools/stage.py --first-upload`（mod.io のページがまだ無いときだけ付ける）。
5. ゲームの MOD hub からアップロードする。ページの説明文は `docs/modio_description.md`。
6. 下の MOD ID を書く。

## 更新

1. `python3 tools/release.py patch`（または minor / major / X.Y.Z）。
2. ゲームを止めて `local/mods/` へ取り込み、`python3 tools/stage.py`（`--first-upload` は付けない）。revision がアップロード済みより大きくないと止まる。
3. ゲームの MOD hub で Revalidate と Update。変更の欄にはその版の節を写す。

## mod.io の MOD ID の控え

- MOD ID: （初回の公開後に書く）
- ゲームは、これをステージングのコピーの `_metadata/mod.io_fileid.txt` に書く。`stage.py` が置き直しのたびに引き継ぐ。リポジトリには入れない（zip に入ってしまうため）。無いままアップロードすると 2 つ目のページができるので、消えたときは上の番号を書いて戻す。
