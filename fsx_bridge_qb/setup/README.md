The bridge writes these files:

| File | |
|---|---|
| `generated.toml` | Lines for `fsx.toml`, from the command `fsx_bridge_qb setup` |
| `catalog.json`, `client/catalog.json` | The items and groups of the last start. Scripts read them while they start |

`shared` is for the files of your old `qb-core/shared`: [Your QB items, jobs and vehicles](https://github.com/fsx-framework/fsx-bridge-qb/blob/main/docs/installation.md#your-qb-items-jobs-and-vehicles).

`item-pictures` is for the pictures of your items: [Item pictures](https://github.com/fsx-framework/fsx-bridge-qb/blob/main/docs/other-resources.md#item-pictures).

`empty-resource` is for scripts that need a QB resource you do not have: [Other QB resources](https://github.com/fsx-framework/fsx-bridge-qb/blob/main/docs/other-resources.md#what-the-bridge-answers-for).
