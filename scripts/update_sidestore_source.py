#!/usr/bin/env python3
"""Generate or update AltStore 2.0 / SideStore source.json for YuriShelf."""

import argparse
import json
import os
from datetime import datetime, timezone
from pathlib import Path


def build_base_source(repo: str, branch: str) -> dict:
    icon_url = f"https://raw.githubusercontent.com/{repo}/{branch}/YuriShelfApp/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
    repo_url = f"https://github.com/{repo}"
    return {
        "name": "YuriShelf 百合書架",
        "subtitle": "台灣百合漫畫／輕小說個人書庫管理",
        "description": "百合漫畫與輕小說個人書庫管理 App 官方自動更新來源（支援 SideStore / AltStore）。",
        "iconURL": icon_url,
        "website": repo_url,
        "tintColor": "#C98C9B",
        "featuredApps": ["com.yurishelf.app"],
        "apps": [
            {
                "name": "百合書架",
                "bundleIdentifier": "com.yurishelf.app",
                "developerName": repo.split("/")[0],
                "subtitle": "台灣百合漫畫／輕小說個人書庫管理",
                "localizedDescription": "專為台灣百合漫畫與輕小說收藏打造的原生 SwiftUI 個人書庫管理 App。支援台灣書店（台灣角川、金石堂、墊腳石）ISBN 單本與批次掃描、清單／2–4 欄封面牆、系列分組、待買清單一鍵入庫、購買查重、批量管理（左側滑選）、價格整理、深淺雙主題 × 4 款強調色、曬書架海報、完整備份還原與三尺寸桌面小工具。",
                "iconURL": icon_url,
                "tintColor": "#C98C9B",
                "category": "utilities",
                "screenshotURLs": [
                    f"https://raw.githubusercontent.com/{repo}/{branch}/docs/screenshots/01-bookshelf-dark.png",
                    f"https://raw.githubusercontent.com/{repo}/{branch}/docs/screenshots/02-cover-wall-dark.png",
                    f"https://raw.githubusercontent.com/{repo}/{branch}/docs/screenshots/03-book-detail.png",
                    f"https://raw.githubusercontent.com/{repo}/{branch}/docs/screenshots/09-light-cover-wall.png",
                    f"https://raw.githubusercontent.com/{repo}/{branch}/docs/screenshots/10-settings-themes.png",
                ],
                "versions": [],
                "appPermissions": {
                    "entitlements": [
                        "com.apple.security.application-groups"
                    ],
                    "privacy": {
                        "NSCameraUsageDescription": "需要使用相機掃描書籍背面的 ISBN 條碼，快速查詢台灣書目與加入書架。",
                        "NSPhotoLibraryUsageDescription": "需要使用相簿權限，讓您上傳自訂封面或從照片辨識 ISBN 條碼。"
                    }
                }
            }
        ],
        "news": []
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Update SideStore / AltStore source.json")
    parser.add_argument("--source-file", default="source.json", help="Path to source.json")
    parser.add_argument("--repo", required=True, help="GitHub owner/repo, e.g. KuoZi1030/YuriShelf")
    parser.add_argument("--branch", default="main", help="Default branch name")
    parser.add_argument("--version", required=True, help="App marketing version, e.g. 1.1.5")
    parser.add_argument("--build-version", required=True, help="App build version / run number")
    parser.add_argument("--download-url", required=True, help="Direct HTTPS URL to the .ipa file")
    parser.add_argument("--ipa-path", help="Local path to .ipa file to read exact byte size")
    parser.add_argument("--size", type=int, help="Explicit byte size if --ipa-path is omitted")
    parser.add_argument("--notes", default="", help="Release description for this version")
    parser.add_argument("--date", default="", help="ISO-8601 UTC timestamp (defaults to now)")
    parser.add_argument("--min-os", default="17.0", help="Minimum iOS version")
    args = parser.parse_args()

    if args.size is not None:
        ipa_size = args.size
    elif args.ipa_path and os.path.isfile(args.ipa_path):
        ipa_size = os.path.getsize(args.ipa_path)
    else:
        raise SystemExit("Either --ipa-path (existing file) or --size must be provided.")

    release_date = args.date.strip() or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    source_path = Path(args.source_file)

    if source_path.is_file():
        data = json.loads(source_path.read_text(encoding="utf-8"))
        if not isinstance(data, dict) or not data.get("apps"):
            data = build_base_source(args.repo, args.branch)
    else:
        data = build_base_source(args.repo, args.branch)

    # Keep top-level metadata fresh
    base = build_base_source(args.repo, args.branch)
    for key in ("name", "subtitle", "description", "iconURL", "website", "tintColor", "featuredApps"):
        data[key] = base[key]

    app = data["apps"][0]
    for key in ("name", "bundleIdentifier", "developerName", "subtitle", "localizedDescription", "iconURL", "tintColor", "category", "screenshotURLs", "appPermissions"):
        app[key] = base["apps"][0][key]

    new_entry = {
        "version": args.version,
        "buildVersion": str(args.build_version),
        "date": release_date,
        "localizedDescription": args.notes.strip() or f"YuriShelf v{args.version} 更新",
        "downloadURL": args.download_url,
        "size": int(ipa_size),
        "minOSVersion": args.min_os
    }

    existing_versions = [
        v for v in app.get("versions", [])
        if not (v.get("version") == new_entry["version"] and str(v.get("buildVersion", "")) == new_entry["buildVersion"])
        and v.get("downloadURL") != new_entry["downloadURL"]
    ]
    app["versions"] = ([new_entry] + existing_versions)[:20]

    source_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Updated {source_path} with version {args.version} (build {args.build_version}, {ipa_size} bytes)")


if __name__ == "__main__":
    main()
