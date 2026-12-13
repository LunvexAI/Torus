#!/usr/bin/env python3
"""将 docs/assets 下的主图标同步至官网静态目录，生成标准图标并清理旧截图目录。"""

from pathlib import Path
import shutil
from PIL import Image


def sync_icons(repo_root: Path, assets_dir: Path) -> None:
    """复制主图标并生成标准尺寸的 favicon 与 Apple Touch 图标。"""
    src_icon = repo_root / "docs" / "assets" / "torus-icon.png"
    if not src_icon.exists():
        raise FileNotFoundError(f"缺少主图标源文件: {src_icon}")

    assets_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src_icon, assets_dir / "torus-icon.png")

    with Image.open(src_icon) as img:
        rgba = img.convert("RGBA")
        rgba.resize((180, 180), Image.Resampling.LANCZOS).save(
            assets_dir / "apple-touch-icon.png", format="PNG", optimize=True
        )
        rgba.resize((64, 64), Image.Resampling.LANCZOS).save(
            assets_dir / "favicon.png", format="PNG", optimize=True
        )


def remove_legacy_screenshots(assets_dir: Path) -> None:
    """移除官网不再使用的静态截图目录，保持极简部署体积。"""
    screenshots_dir = assets_dir / "screenshots"
    if screenshots_dir.exists():
        shutil.rmtree(screenshots_dir)


def main() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    assets_dir = repo_root / "website" / "assets"
    sync_icons(repo_root, assets_dir)
    remove_legacy_screenshots(assets_dir)
    print(f"已同步品牌图标并清理截图目录: {assets_dir}")


if __name__ == "__main__":
    main()
