# Torus 官方网站 (`torus.lunvexai.com`)

本目录存放 **Torus（环枢）** 的纯静态产品官网源码，零构建依赖，可直接部署至 **Cloudflare Pages**。

## Cloudflare Pages 部署配置

| 配置项 | 填写值 |
| :--- | :--- |
| **Git 仓库** | `LunvexAI/Torus` |
| **Production branch（生产分支）** | `main` |
| **Framework preset（框架预设）** | `None` |
| **Build command（构建命令）** | （留空） |
| **Build output directory（构建输出目录）** | `website` |
| **Custom domain（自定义域名）** | `torus.lunvexai.com` |

## 本地同步截图与预览

```bash
# 当 docs/assets 下图标或中英文截图更新后，重新同步并压缩导出 WebP 资产
python3 scripts/sync-website-assets.py

# 启动本地静态服务器进行预览
python3 -m http.server 4173 --directory website
```
