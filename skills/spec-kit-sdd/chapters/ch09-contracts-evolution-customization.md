# Chapter 9: Contracts, Evolution & Customization

## Core Idea

Contract-driven development makes cross-component collaboration explicit — one authoritative owner per contract, agreed before dependent implementation, updated deliberately by version. After delivery, an explicit persistence model governs how specs age, evolution runs through the same delivery loop, and the toolkit is customized through layered building blocks (extensions, presets, overrides, workflows, bundles).

## Frameworks Introduced

- **Contract-Driven Development**: Agree on the contract an external consumer can rely on, implement each side against it, and verify both sides meet their obligations. Product requirements establish intended behavior; contracts define how components collaborate; each component's plan describes its internal solution. Define the interaction boundary first, rather than treating repository boundaries as the design.
  - When to use: Whenever a component exposes an interface across an implementation boundary — "external" means outside the component's implementation boundary, not necessarily outside its process, repository, or organization (website→API, service→service, app→library, automation→CLI, file exchange). Repository layout does not determine whether a contract is needed; not every contract needs a separate schema or registry.
  - What the contract defines: inputs/outputs (formats, validation rules); behavior and error cases; interaction guarantees (idempotency, event ordering, retries, timeouts); compatibility, versioning, deprecation policy; verification criteria. A schema alone may not capture the agreement — the shape of an order request does not explain whether retrying it can create a second order.
  - How (six steps): 1) **Establish intent, identify interfaces** (`/speckit.specify`) — if no contract exists, defining it is part of the work. 2) **Agree before dependent implementation** — during `/speckit.plan` the owner drafts the contract and reviews it with consumers. 3) **Supply the agreement to each project** — exact version plus accessible content; a link does not make another repository's files available; reference the contract rather than copying another project's plan. 4) **Plan verification explicitly** — `/speckit.tasks` includes provider and consumer contract tests with negative cases; consumer tests against mocks do not establish real provider conformance. 5) **Implement and validate each side** — if implementation reveals a contract problem, revise the authoritative agreement and reconcile affected artifacts rather than privately changing a copy. 6) **Release compatible implementations** — track which deployed versions support which contract versions; sequence rollout/rollback around those dependencies; agree on migration and overlap period for breaking changes.
  - Notes: `/speckit.plan` already produces feature-scoped `contracts/` artifacts when external interfaces are involved — choose explicitly which artifact is authoritative and record the approved source and version in the feature artifacts. The guide introduces no automatic contract synchronization, cross-repository dependency resolution, or release orchestration.

- **One Authoritative Owner, Deliberate Sharing**: One side owns the authoritative contract; the other consumes it — usually the component exposing the interface owns it. Ownership does not mean unilateral changes; affected consumers participate in agreeing on changes.
  - When to use: Every contract, in every repository layout.
  - How: Share per Reference Tables — by reference (same repository), pinned versioned artifact/package, or synchronized copy (different repositories). A synchronized copy records its authoritative source and exact version or commit, is read-only input, and changes are proposed at the source; an adjacent README records source repository, path, immutable revision or artifact digest, and update procedure (a package lockfile records the equivalent). Consumers need access to the contract artifact, not the provider's implementation repository.
  - Failure mode: updates must be deliberate — agree at the source, publish a version, review the update in each consumer; never silently synchronize everyone to "latest". A pinned contract identifies an agreement; it does not guarantee the deployed provider still supports it.

- **Provider-First Rollout and Rollback Ordering**: A five-step discipline for evolving a contract already in use across independently deployed components.
  - When to use: Any compatible or breaking change to an agreed contract.
  - How: 1) **Publish a compatible change** — explicit version, schema and compatibility fixtures; verify omitting the new field preserves existing behavior. 2) **Deploy support before enabling use** — provider first supporting old and new consumers, then enable the dependent consumer behavior; ordering follows the interface dependency, not repository names or PR merge order. 3) **Prepare version-aware integration tests** — select expectations by supported contract version or explicit capability, not branch name; keep existing compatibility checks required; make the new end-to-end gate required before enabling. 4) **Track readiness with immutable references** — link contract, releases, end-to-end results, and old-path removal criteria to exact commits or release artifacts; distinguish merged from deployed, ready implementations. 5) **Preserve a rollback path** — roll back the consumer's new behavior before the provider; check persisted-state and configuration compatibility too (reversing deploy order alone does not undo data changes); remove the old contract only in a later cleanup once no supported consumers depend on it. For unavoidable breaking changes: expand support to allow migration, move consumers deliberately, then retire the old behavior — a published contract does not turn separate deployments into a transaction.

- **Four Persistence Models**: Spec Kit leaves teams in control of what happens to `spec.md`, `plan.md`, `tasks.md` after delivery; none of the four models is the default or required. All four retain the constitution as the overarching specification and share the same delivery process — persistence is the choice of what to retain and maintain **after delivery**, not an alternative way to deliver. Models and tradeoffs are compared in Reference Tables.
  - When to use: After the first delivered change, when the team must agree on how feature artifacts age.
  - How: Choose among **flow-back** (accepted discoveries may edit any artifact, then reconcile), **flow-forward** (completed artifacts immutable; new requirements get a new feature directory), **living spec** (`spec.md` is the contract, updated first; `plan.md`/`tasks.md` regenerated as disposable derivations), **constitution-only** (constitution is the only long-lived Spec Kit artifact in version control; feature artifacts retired after delivery — archived externally or discarded per policy — after preserving enduring knowledge in an agreed home such as product documentation, design records, or an issue tracker). Decide with three questions: Should completed feature artifacts remain in the repository (and if not, where do enduring requirements live)? If retained, are feature directories historical records or editable work areas? Is a retained `spec.md` the single source of truth, or are `plan.md`/`tasks.md` co-equal sources? Document the convention in the constitution or onboarding notes.
  - Retiring artifacts (constitution-only): preserve enduring requirements, acceptance criteria, and decisions in their agreed home first (amend the constitution only when governing principles change — do not turn it into a collection of feature specifications); archive externally or discard per retention policy; exclude future artifacts from version control or remove tracked ones through a reviewed change — `specs/` in `.gitignore` does not untrack committed files or erase history. Spec Kit's own repository illustrates the model: it tracks `.specify/memory/constitution.md` while `specs/` is gitignored.
  - Related temporal framing: **spec-first** (spec written before coding, then discarded), **spec-anchored** (spec kept for future changes), **spec-as-source** (spec is the only human-edited source; implementation regenerated from it) — a separate question from which artifacts persist.

- **Spec Evolution Delivery Loop**: When requirements change or implementation discoveries call for revising an existing feature, make the next intended contract explicit and deliver against it.
  - When to use: Delivering a change to an existing feature in an initialized repository.
  - How: 1) **Assess the change** — review feature artifacts, implementation, tests, and maintained documentation; distinguish a defect against agreed intent from a proposed change to that intent (implementation is evidence, not a replacement source of requirements); decide whether the discovery changes intended behavior, implementation strategy, task breakdown, or only code — its origin does not determine which artifact is authoritative. 2) **Make the revised intent explicit** — start from a clean tree or dedicated branch; follow the team's persistence convention (new directory vs. revision; if artifacts were retired, use maintained requirements and decision records for context); write the contract in `spec.md`, the approach in `plan.md`, the breakdown in `tasks.md`, then run `/speckit.analyze` to report cross-artifact inconsistencies. Core has no command that automatically reconciles the three artifacts — analyze reports without editing; reconcile directly or via an extension, preserving implementation rationale before replacing derived artifacts. Reflect accepted intent changes in the affected artifacts; never leave lower-level changes contradicting a spec meant to remain trustworthy. 3) **Deliver and assess** — `/speckit.implement` → review implementation and artifact diffs → `/speckit.converge` (governed by the constitution) → repeat until complete. Converge is **append-only**: its only write is adding remaining work to `tasks.md`; it never rewrites artifacts to accept code as a replacement for documented intent. Revising artifacts does not by itself deliver changed behavior — complete the delivery loop, then apply the retention policy separately.

- **Customization Building Blocks with Layered Resolution**: The three first-party processes are starting points, not limits — match the goal to the mechanism (full mapping in Reference Tables): **integration**, **extension**, **preset**, **project-local override**, **workflow**, **workflow step package**, **bundle**.
  - When to use: Adapting Spec Kit to team process, regulatory needs, or domain terminology.
  - How: Extensions expand *what Spec Kit can do* via commands, templates, scripts, and hooks (first-party examples: the bundled bug and assess extensions); presets override templates and commands supplied by the core **and by installed extensions**, stacking with priorities. For a one-off, place an override in `.specify/templates/overrides/` rather than creating a reusable preset. Templates resolve when needed, first match by default, in the replacement order shown in Reference Tables. Commands differ: installing extensions or presets **materializes** command files into the active integration's directory; agents do not re-resolve that stack per invocation, and removing an overriding component restores the surviving layer through reconciliation. Bundles package extensions, presets, workflows, and workflow steps as one versioned setup; the `bundle.yml` manifest pins components and may target an integration (an integration-agnostic bundle inherits the project's active integration) — inspect with `specify bundle info` before `specify bundle install`.

## Key Concepts

- **Contract**: The observable obligations letting each side of an interface be implemented without depending on the other's internals — inputs/outputs, behavior, interaction guarantees, compatibility/versioning, verification criteria.
- **Authoritative owner**: The one side owning the authoritative contract for an interface, usually the component exposing it; ownership does not mean unilateral changes.
- **Synchronized copy / pinned version**: A read-only consumer-side contract copy recording its authoritative source and exact version or commit; a pinned version identifies an agreement but does not guarantee the deployed provider still supports it.
- **Flow-back / flow-forward / living spec / constitution-only**: The four post-delivery persistence models for feature artifacts.
- **Append-only converge**: `/speckit.converge` can only add remaining work to `tasks.md`; it never rewrites artifacts to accept code as a replacement for documented intent.

## Mental Models

- Think of a contract as the agreement that lets each side be implemented without depending on the other's internals — define the interaction boundary first, not the repository boundary.
- Think of persistence as a second, separate question from delivery: all four models share the same delivery process and differ only in what is retained afterward.
- Think of rollout ordering as following the interface dependency: provider support deploys before consumer use is enabled, and the consumer rolls back before the provider.
- Think of template customization as a layered stack resolved first-match: project-local overrides over presets over extensions over core.

## Anti-patterns

- **Treating repository boundaries as the design**: define the interaction boundary first; repository layout only changes how the agreement is shared.
- **Silently synchronizing consumers to "latest"**: updates are deliberate — agree at the source, publish a version, review in each consumer.
- **Editing a consumer's synchronized copy to invent unsupported behavior**: treat the copy as read-only; propose changes at the source.
- **Assuming a schema captures the full agreement**: document semantics such as idempotency, retries, and error behavior that a data shape cannot express.
- **Expecting analyze or converge to reconcile artifacts**: analyze reports inconsistencies without editing; converge is append-only; neither selects a persistence strategy.

## Code Examples

```text
inventory-repo/
  .specify/
  contracts/inventory-api.yaml     # authoritative Inventory API contract
  specs/001-reserve-inventory/

orders-repo/
  .specify/
  contracts/orders-api.yaml        # authoritative Orders API contract
  contracts/inventory-api.yaml     # read-only copy pinned to Inventory API 1.0.0
  contracts/README.md              # source revision and sync procedure
  specs/001-place-order/

website-repo/
  .specify/
  contracts/orders-api.yaml        # read-only copy pinned to Orders API 1.0.0
  contracts/README.md              # source revision and sync procedure
  specs/001-checkout/
```

- **What it demonstrates**: One authoritative owner per contract across repositories, with consumers holding read-only pinned copies and a README recording source revision and sync procedure (filenames and versions illustrative, not a required layout).

```bash
# Extensions: add capabilities
specify extension search
specify extension add <extension-name>

# Presets: change how a process works (stackable with priorities)
specify preset search
specify preset add <preset-name>

# Bundles: role-based setups — inspect before installing
specify bundle search
specify bundle info <bundle-id>
specify bundle install <bundle-id>
```

- **What it demonstrates**: The customization CLI surface for extensions, presets, and bundles.

## Reference Tables

**How to share the contract:**

| Situation | How to share the contract |
| --- | --- |
| Both sides in the same repository | Reference the same authoritative file or artifact; independently released components still record the contract version they support |
| Sides in different repositories | Publish a versioned contract artifact/package to pin, or synchronize a copy into each consuming repository |
| Consumer keeps a synchronized copy | Record authoritative source and exact version/commit; treat the copy as read-only; propose changes at the source |

**Persistence model comparison:**

| Model | Post-delivery maintenance rule | Best fit | Watch out for |
| --- | --- | --- | --- |
| Flow-back spec | Reflect accepted discoveries in any artifact, then reconcile | Fast iteration and close collaboration | Silent drift between artifacts |
| Flow-forward spec | Create a new feature directory for new requirements | Audit trails and historical clarity | Duplicate or fragmented context |
| Living spec | Edit `spec.md`; regenerate derived artifacts | Spec as contract | Lost rationale in regenerated files |
| Constitution-only | Retain the constitution; retire completed feature artifacts from the repository | Delivery artifacts with enduring knowledge maintained elsewhere | Lost requirements or rationale without a lasting home |

**Customization building blocks:**

| Goal | Use |
| --- | --- |
| Connect Spec Kit to a coding agent or adapt command/skill delivery | Integration |
| Add a new command, capability, or process; integrate an external tool or service | Extension |
| Change format/terminology of specs, plans, or tasks; enforce standards in templates | Preset |
| Make a one-off template adjustment in a single project | Project-local override |
| Automate a multi-step process | Workflow |
| Add a custom executable step type for workflows | Workflow step package |
| Provision a complete role-based setup in one operation | Bundle |

**Default template replacement order:**

| Priority | Layer |
| --- | --- |
| 1 | Project-local overrides (`.specify/templates/overrides/`) |
| 2 | Installed presets, in priority order |
| 3 | Installed extensions, in priority order |
| 4 | Spec Kit core templates in `.specify/templates/` |

## Worked Example

**Checkout across three services (website, orders, inventory), each in its own repository, with no agreed contracts yet.** Requirement: *a customer can place an order only when its items can be reserved, and retrying a request must not create a duplicate order or reservation.* (1) **Identify two contracts**: Orders API (owner: orders service; consumer: website) — accept an order request with an idempotency key, return the order or a defined failure, retries must not create duplicates; Inventory API (owner: inventory service; consumer: orders service) — reserve all items or report insufficient stock without partial reservation. The orders service is provider on one interface and consumer on the other; it owns the Orders API contract, not the Inventory API contract. (2) **Share deliberately**: each owner publishes its approved contract (1.0.0); consumers pin read-only copies (layout above). (3) **Specify and plan locally** against those agreements — the orders plan accounts for both contracts and for failures between reservation and order creation; each local spec records contract versions and links to the same product-feature issue (traceability, not a shared implementation plan). (4) **Implement and verify** both interfaces, including retries, insufficient stock, and failures; validate the complete checkout path. (5) **Roll out provider-first**: inventory implementation available before enabling orders, then website checkout — publishing a contract alone does not make its implementation available. (6) **Evolve deliberately**: when Orders API 1.1.0 adds an optional delivery note, propose and review the change in `orders-repo`, verify compatibility, then let the website deliberately adopt the new version — never edit the website's synchronized copy to invent unagreed support. If all three components move into one repository, reference the authoritative contracts directly: the contract connects the implementations; repository layout only changes how that agreement is shared.

## Key Takeaways

1. Define a contract whenever a component exposes an interface across an implementation boundary — regardless of repository layout — and agree on it during planning before either side implements assumptions about the other.
2. Give every contract one authoritative owner; share by reference or pinned artifact/read-only copy; update only through deliberate, reviewed version changes — never silent sync to "latest".
3. Document observable semantics — idempotency, retries, error cases — that a schema alone cannot express; verify both sides with provider and consumer contract tests including negative cases.
4. Sequence rollout and rollback around interface dependencies: provider support before consumer use, consumer rollback before provider.
5. Choose a persistence model explicitly after delivery (flow-back, flow-forward, living spec, constitution-only) using the three deciding questions, and document the convention.
6. Evolve specs by making revised intent explicit, running analyze, reconciling directly, and completing the implement → converge loop — converge is append-only.
7. Customize through the layered building blocks (extensions, presets, overrides, workflows, step packages, bundles); templates resolve first-match while commands are materialized at install time.

## Connects To

- **Ch 8 (adoption & complex features)**: Interacting monorepo projects use contracts with one authoritative owner; adoption step 5 is the persistence-model choice; the spec-of-specs roadmap provides the traceability backbone.
- **Ch 3 / Ch 4**: The contract workflow and evolution loop build on the standard specify → plan → tasks → analyze → implement → converge commands.
- **Ch 10 (core CLI/configuration)**: `/speckit.plan`'s feature-scoped `contracts/` artifacts and analyze/converge responsibilities are core behaviors.
- **Ch 11–12**: Community components come through catalogs (review source before installing); integrations deliver commands/skills to the agent, distinct from extensions.
- **Ch 13–17**: Deep dives on extensions, presets, workflows, workflow steps, and bundles.
- **External concepts**: Consumer-driven contract testing; OpenAPI; semantic versioning; Martin Fowler's SDD tooling overview (spec-first / spec-anchored / spec-as-source).

<!-- Sources: how-to/contract-driven-development.md, how-to/persisting-specs.md, how-to/evolving-specs.md, how-to/customization.md -->
