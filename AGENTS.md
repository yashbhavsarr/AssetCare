# AssetCare development rules

- Work on `develop` only. Check the branch and working tree first. Preserve unrelated changes. Commit or push only when explicitly requested.
- Follow the scope and acceptance criteria in [the roadmap](docs/roadmap.md). Phase 0.8 permits documentation only. Get approval for the [draft data model](docs/data-model.md) before creating metadata.
- Use free Salesforce Developer Edition only. Exclude paid add-ons, Field Service, paid external services and package dependencies.
- For future org operations, explicitly pass `--target-org AssetCareDev` and verify the alias identifies the intended Developer Edition org. Stop if the target is uncertain or the command cannot select it explicitly. Never modify another org or `main`.
- Keep credentials, tokens, auth URLs and authentication files out of Git, logs and documentation. Use fictional sample data only.
- Prefer standard objects, validation rules and Flow. Document the business requirement and declarative limitation before adding Apex or LWC.
- Enforce record sharing, object permissions (CRUD) and field-level security (FLS). Review automation execution context and test restricted access.
- Bulkify queries and writes, avoid them inside loops and check governor limits across the full transaction. Test successful, rejected, repeated and bulk operations with meaningful assertions.
- Update affected documentation alongside approved changes. Distinguish proposed behavior from verified results.
