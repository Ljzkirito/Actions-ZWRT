#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
#
# 手动 workflow 调用：把三个预编译 Prism 包更新到各自上游最新 Release。
#   - prism-core-mihomo:    v62p7w24s9-pixel/mihomo-zte
#   - prism-core-singbox:   v62p7w24s9-pixel/sing-box-zte
#   - prism-ui-metacubexd:  MetaCubeX/metacubexd
#
# 只改 packages/*/Makefile 中的版本、发布修订号、哈希与描述里的版本号，
# 所有目标先全部查询成功再统一写盘，任一失败时不会留下半更新状态。

import hashlib
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGES = ROOT / "packages"

TIMEOUT = 60
USER_AGENT = "zwrt-prism-package-updater"

TARGETS = [
    {
        "name": "prism-core-mihomo",
        "kind": "core",
        "path": PACKAGES / "prism-core-mihomo" / "Makefile",
        "repo": "v62p7w24s9-pixel/mihomo-zte",
        "asset_template": "mihomo-linux-arm64-v{version}-zxsec.{release}.gz",
    },
    {
        "name": "prism-core-singbox",
        "kind": "core",
        "path": PACKAGES / "prism-core-singbox" / "Makefile",
        "repo": "v62p7w24s9-pixel/sing-box-zte",
        "asset_template": "sing-box-linux-arm64-{version}-zxsec.{release}.gz",
    },
    {
        "name": "prism-ui-metacubexd",
        "kind": "ui",
        "path": PACKAGES / "prism-ui-metacubexd" / "Makefile",
        "repo": "MetaCubeX/metacubexd",
        "asset_template": "compressed-dist.tgz",
    },
]


def api_headers():
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": USER_AGENT,
        "X-GitHub-Api-Version": "2022-11-28",
    }
    token = os.environ.get("GITHUB_TOKEN", "").strip()
    if token:
        headers["Authorization"] = "Bearer " + token
    return headers


def fetch_json(url):
    req = urllib.request.Request(url, headers=api_headers())
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", "replace").strip()
        raise RuntimeError(f"HTTP {exc.code} for {url}: {body[:300]}")
    except urllib.error.URLError as exc:
        raise RuntimeError(f"request failed for {url}: {exc.reason}")


def download_sha256(url):
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    digest = hashlib.sha256()
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            while True:
                chunk = resp.read(1024 * 1024)
                if not chunk:
                    break
                digest.update(chunk)
    except (urllib.error.HTTPError, urllib.error.URLError) as exc:
        raise RuntimeError(f"asset download failed for {url}: {exc}")
    return digest.hexdigest()


def resolve_release(target):
    release = fetch_json(f"https://api.github.com/repos/{target['repo']}/releases/latest")
    tag = (release.get("tag_name") or "").strip()
    if not tag:
        raise RuntimeError("latest release has no tag_name")

    if target["kind"] == "core":
        match = re.fullmatch(r"v?([0-9]+(?:\.[0-9]+)*)-zxsec\.([0-9]+)", tag)
        if not match:
            raise RuntimeError(f"unsupported release tag format: {tag}")
        version, pkg_release = match.group(1), match.group(2)
    else:
        match = re.fullmatch(r"v?([0-9]+(?:\.[0-9]+)*)", tag)
        if not match:
            raise RuntimeError(f"unsupported release tag format: {tag}")
        version, pkg_release = match.group(1), "1"

    asset_name = target["asset_template"].format(version=version, release=pkg_release)
    assets = {a.get("name"): a for a in (release.get("assets") or [])}
    asset = assets.get(asset_name)
    if not asset:
        raise RuntimeError(f"release {tag} missing asset {asset_name}")

    digest = (asset.get("digest") or "").strip()
    match = re.fullmatch(r"sha256:([0-9a-fA-F]{64})", digest)
    if match:
        pkg_hash = match.group(1).lower()
    else:
        url = asset.get("browser_download_url")
        if not url:
            raise RuntimeError(f"asset {asset_name} has neither digest nor download URL")
        pkg_hash = download_sha256(url)

    return {
        "tag": tag,
        "version": version,
        "release": pkg_release,
        "hash": pkg_hash,
        "asset": asset_name,
    }


def read_field(text, name):
    match = re.search(rf"^{re.escape(name)}:=(.*)$", text, re.MULTILINE)
    if not match:
        raise RuntimeError(f"Makefile missing field {name}")
    return match.group(1).strip()


def replace_field(text, name, value):
    new_text, count = re.subn(
        rf"^{re.escape(name)}:=.*$",
        lambda m: f"{name}:={value}",
        text,
        count=1,
        flags=re.MULTILINE,
    )
    if count != 1:
        raise RuntimeError(f"failed to update Makefile field {name}")
    return new_text


def prepare_update(target, info):
    path = target["path"]
    old_text = path.read_text(encoding="utf-8")
    new_text = old_text

    old_version = read_field(old_text, "PKG_VERSION")
    old_release = read_field(old_text, "PKG_RELEASE")
    old_hash = read_field(old_text, "PKG_HASH")

    if old_version != info["version"]:
        new_text = replace_field(new_text, "PKG_VERSION", info["version"])
    if target["kind"] == "core" and old_release != info["release"]:
        new_text = replace_field(new_text, "PKG_RELEASE", info["release"])
    if old_hash != info["hash"]:
        new_text = replace_field(new_text, "PKG_HASH", info["hash"])

    final_release = info["release"]
    if target["kind"] == "core":
        new_text, _ = re.subn(
            r"\(v[0-9]+(?:\.[0-9]+)*-zxsec\.[0-9]+,",
            f"(v{info['version']}-zxsec.{info['release']},",
            new_text,
            count=1,
        )
    elif old_version != info["version"]:
        # MetaCubeXD 仓位发布号由本仓库维护，只有上游版本变化时重置为 1。
        final_release = "1"
        new_text = replace_field(new_text, "PKG_RELEASE", final_release)
        new_text, _ = re.subn(
            r"\(v[0-9]+(?:\.[0-9]+)*, compressed-dist\.tgz\)",
            f"(v{info['version']}, compressed-dist.tgz)",
            new_text,
            count=1,
        )
    else:
        final_release = old_release

    changed = new_text != old_text
    summary = {
        "old": f"{old_version}-r{old_release} [{old_hash[:12]}]",
        "new": f"{info['version']}-r{final_release} [{info['hash'][:12]}]",
        "changed": changed,
    }
    return new_text if changed else None, summary


def main():
    resolved = {}
    errors = []

    for target in TARGETS:
        try:
            resolved[target["name"]] = resolve_release(target)
            info = resolved[target["name"]]
            print(
                f"[prism-packages] {target['name']}: upstream {info['tag']} "
                f"({info['asset']}) sha256={info['hash'][:12]}…"
            )
        except Exception as exc:
            errors.append(f"{target['name']}: {exc}")

    if errors:
        for err in errors:
            print(f"::error::{err}", file=sys.stderr)
        return 1

    pending = []
    try:
        for target in TARGETS:
            new_text, summary = prepare_update(target, resolved[target["name"]])
            status = "updated" if summary["changed"] else "up to date"
            print(f"[prism-packages] {target['name']}: {status} {summary['old']} -> {summary['new']}")
            if new_text is not None:
                pending.append((target["path"], new_text))
    except Exception as exc:
        print(f"::error::update preparation failed: {exc}", file=sys.stderr)
        return 1

    for path, new_text in pending:
        path.write_bytes(new_text.encode("utf-8"))
        print(f"[prism-packages] wrote {path.relative_to(ROOT)}")

    if not pending:
        print("[prism-packages] all packages already up to date")
    return 0


if __name__ == "__main__":
    sys.exit(main())
