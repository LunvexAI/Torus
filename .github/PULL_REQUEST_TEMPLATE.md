## 变更说明

请简要描述本次 Pull Request 解决的问题、实现的功能或优化点，并在相关 Issue 存在时附上编号（如 `Closes #123`）。

## 验证结果

请勾选并贴出本地实际运行通过的命令输出摘要：

- [ ] `bash scripts/verify-local.sh`（C 硬件桥接测试 + Swift 单元测试全绿）
- [ ] `bash scripts/release-preflight.sh`（5 语本地化一致性 + `TorusPowerHelper --self-test` 全绿）
- [ ] 如涉及 UI 或菜单栏交互改动，已在实机打包验证（`VERSION=1.0.0 REQUIRE_SIGNING=0 bash scripts/release.sh`）

## 工程护栏检查清单

- [ ] 遵守单向依赖边界：`Torus -> TorusCore -> TorusHardwareBridge`，未引入反向依赖。
- [ ] 严格遵守诚信原则：无乐观假成功（如系统/DDC 写入必须基于真实回读结果）。
- [ ] 如新增或修改用户可见文案，已同步更新全部 5 套 `.lproj`（`zh-Hans` / `zh-Hant` / `en` / `ja` / `ko`）及 `InfoPlist.strings`，严禁硬编码或插入 emoji 装饰。
- [ ] 相关逻辑改动已补充或更新对应的单元测试，并同步更新必要的架构文档或 `CHANGELOG.md`。
