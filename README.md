# AssetCare — Enterprise Warranty & Service Management System

Vertex Industrial Solutions, a fictional industrial equipment manufacturer, needs to trace each delivered unit from its sale through warranty coverage and repair. The planned system will help service staff verify coverage, assign technicians, record spare parts and report on service outcomes.

**Status** · Phase 0.9 finalized the V1 architecture and inspected AssetCareDev read-only. The repository contains a Salesforce DX scaffold. Business features are planned.

## Planned workflow

Product catalogue → Lead → Account, Contact and Opportunity → Closed Won → Full delivery confirmation → One Asset per equipment unit → Warranty activation → Case → Warranty verification → Customer estimate approval when out of warranty → Technician assignment → Repair and spare parts consumption → Service closure → Analytics

V1 uses globally unique serials, one warranty period per Asset and one Case for each complaint and repair. Technician records require no additional user licenses. Product2 covers equipment and spare parts. Usage entries deduct stock from a single warehouse once per event.

V1 excludes partial deliveries, warranty renewals, Work Orders, Field Service, payments, billing, paid add-ons and external integrations.

## Stack and setup

Use free Salesforce Developer Edition, Salesforce CLI and DX, VS Code with Salesforce extensions, and GitHub. The DX project uses `force-app` and source API version 62.0. Planned tools include Flow, validation rules, reports and dashboards, with Apex or Lightning Web Components (LWC) where justified.

1. Open the repository in VS Code and check that `git branch --show-current` returns `develop`.
2. Check the CLI with `sf --version`. Documentation work requires no org connection.
3. Before future org work, verify the existing `AssetCareDev` alias against the intended Developer Edition org. Use `--target-org AssetCareDev` explicitly on every org operation. Keep authentication files and credentials private.

## Project documentation

- [Development rules](AGENTS.md)
- [Requirements](docs/requirements.md)
- [Architecture](docs/architecture.md)
- [V1 data model](docs/data-model.md)
- [Roadmap and acceptance criteria](docs/roadmap.md)
