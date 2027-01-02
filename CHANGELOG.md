# Changelog

## [0.1.34] - 2027-01-01

### Changed
- Enable Self reflection enhancement by default through `extensions.agentic.self.reflection.enhance`. Session, ordinary reflection, and dream reflection use the same default while an explicit `enhance: false` remains a one-call opt-out.
- Keep canonical LLM calls outside the Session lock, retain ordinary eligible tool handling in core, and leave Social-owned reputation admission unchanged. Entra credential maintenance remains opt-in.

## [0.1.33] - 2027-01-01

### Changed
- Use published Legion LLM 0.16.41's canonical `Legion::LLM.chat` for Reflection and SelfTalk. Leave eligible registered tool offers and bounded execution to core, retaining system prompts, service identity, disabled debate and completed typed response checks.
- Accept completed server tool records alongside final assistant text while rejecting pending client calls and unfinished answers. Keep tool output separate from human evidence. Verify the release against the published core artifact without a pinned core companion.

## [0.1.32] - 2026-12-31

### Fixed
- Restore the prior native LLM helper APIs and declared requirement after identifying that published 0.16.41 carries no-tools fields without enforcing them in its native tool loop. The earlier request-carriage checks do not establish execution safety or released-core compatibility.
- Preserve complete response/readiness/refusal coverage and require the actual native tools-disabled predicate and empty dispatch-tool projection. Keep release qualification tied to the exact tested core artifact; do not treat the numeric floor as proof of enforcement.

## [0.1.31] - 2026-12-31

### Fixed
- Use published LLM 0.16.41's canonical one-shot chat API with the existing system, service identity, disabled tool/debate controls and completed-response checks. Keep readiness failures visible and reject a missing message before a builder or inference call.
- Verify all five enrichment requests through the real native request builder and executor construction with synthetic responses, without provider execution. Retain native Data 1.11.24 model binding and its explicit publication prerequisite.

## [0.1.30] - 2026-12-31

### Changed
- Keep all five timers explicitly local and preserve the reviewed runner operation inventory while moving implementation helpers to their domain owners. Public Ruby helper access no longer relies on private visibility.
- Preserve positional contracts and accept additive keyword context. Use native JSON/logging helpers and remove stale lint suppressions.
- Use genuine Self-owned named Data models with native no-argument binding, without passing connections. Preserve legacy identity wire formats and report incomplete per-row saves truthfully, with idempotent retry and no transaction or rollback promise. Requires legion-data 1.11.24.

### Fixed
- Trace background state changes with bounded native metadata, keep inference-call events, and exclude dialogue/reflection/provider payloads from operational log messages.
- Propagate unexpected programming errors separately from domain validation and operational failures. Do not claim generated turns for closed/inactive dialogues or observations for unsupported dimensions.
- Keep token-cache snapshots isolated from caller mutation and handle untagged autobiographical episodes without a numeric/Boolean mismatch.

## [0.1.29] - 2026-12-31

### Fixed
- Support the published Coldstart 0.1.7 imprint APIs without requiring its later bootstrap release. Remove its unnecessary CI/security companion and local Gemfile path substitution. Clarification still requires the native Coldstart enabled setting to be exactly true; missing, false and nonboolean values remain disabled.

## [0.1.28] - 2026-12-31

### Fixed
- Preserve the existing absolute worker credential address through native Crypt logical writes, reads and deletion. Read native unwrapped data and report rejected deletion as false. Requires published legion-crypt 1.6.2.

## [0.1.27] - 2026-12-31

### Fixed
- Store identity secrets through the native crypt owner at the existing absolute path, load declared dependencies directly, and accept additive helper keyword context.
- Propagate programming failures through identity secrets and narrative operations while retaining sanitized operational failure reports and supported validation responses.
- Use the native identity timer cancellation lifecycle without masking an unavailable required method.

## [0.1.26] - 2026-12-30

### Added
- Accept scoped system questions through the existing initiative chooser's optional `questions:` input, retaining typed wonder subjects without human evidence. Existing human need admission and scoring remain unchanged.

### Maintenance
- Compile the SQLite development dependency on Ruby 4.1 previews to match the preview ABI; stable Ruby dependency resolution is unchanged. Run fresh-process client requires after normal Ruby/Bundler startup.

## [0.1.25] - 2026-12-27

### Maintenance
- Test Self and its dependency audit against the same Legion LLM revision with bounded PDF extraction and no pdf-reader dependency. Preserve the existing runtime dependency minimums.

## [0.1.24] - 2026-12-26

### Fixed
- Load complete logging defaults for standalone Self components, sanitize narrative and identity exception events, accept maintenance callback keyword context, and cancel disabled identity timers defensively.
- Report inconclusive Graph lookups without treating them as worker deletion, and route LLM operation failures through native exception handling before re-raising.

## [0.1.23] - 2026-12-24

### Fixed
- Report architecture, identity storage and narrative failures through the native exception handler. Keep provider and narrative error details out of structured events while preserving existing return values.

## [0.1.22] - 2026-12-22

### Added
- Read the idle, narrative decay and voice decay intervals from `extensions.agentic.self`. Require positive whole seconds and retain the existing defaults. The Identity permissions remain independent.
- Emit one native `unknown` event with `action=gaia_llm_call` before each Reflection and SelfTalk chat. Include message and system byte counts without prompt content. Skipped calls emit no call event.
- Report eligible initiative candidates, feedback and check counts, selected reasons and abstentions. Log scoped tick measurements, entropy deferrals, and accepted dream categories.
- Trace direct runners and actor decisions through the native logger. Report reflection and dialogue model sizes, elapsed times and rejected responses. Record identity maintenance admission, skipped work and totals.

## [0.1.21] - 2026-12-22

### Added
- Select one unresolved question during active imprinting. Prioritize a choice about an approved local reference for a supported need, then rank tentative readings by relevance, confidence and uncertainty. Only the selected fact ID leaves Self.
- Respect the live Coldstart switch and the new `extensions.agentic.self.initiative.clarifications_enabled` setting. Requires `lex-coldstart` 0.1.8 or later.
- Compare successive human judgments of verified work in the same domain and scope. When two methods tie, consistent positive feedback can favor an eligible clarification. Missing judgments carry no score.
- Let mechanical dream reflection nominate an existing check or question by category and index. The host can forward that selection without copying reflection prose into a job.

### Fixed
- Accept only completed assistant text without tool calls in SelfTalk and Reflection. Failed, filtered or truncated replies cannot replace local observations, dream reflections, dialogue turns or conclusions.
- Disable automatic identity maintenance by default. Credential refresh requires `rotation_enabled: true` and orphan checks require `orphan_check_enabled: true` in `extensions.agentic.self.identity.entra`. Both timers recheck permission and Data connectivity before dispatch.
- Keep workers active after denied, throttled or transient directory failures. Only HTTP 404 or an explicitly disabled owner on a successful lookup can trigger an automatic pause.

## [0.1.20] - 2026-12-22

### Fixed
- SelfTalk and Reflection use the native chat helper from `legion-llm` 0.16.61 and read the completed assistant message. Each request carries its system prompt, service identity and explicit settings for tools and debate.
- Propagate readiness, routing and provider failures to callers. Standalone clients can still use the local dialogue and reflection engines when the service is stopped or the answer is unusable.
- Load the SelfTalk client independently of host discovery.

## [0.1.19] - 2026-12-18

### Dependencies
- Require `legion-data` 1.11.12 or later for the extension registry and connection-specific local models.
- Require `lex-coldstart` 0.1.7 or later so initiative selection uses the configured observation window.
- Require `legion-settings` 1.4.5 or later for nested extension settings and standalone defaults.
- Require `legion-logging` 1.5.0 or later for native exception reporting in standalone and hosted use.

### Added
- `Legion::Extensions::Agentic::Self.choose_initiative` ranks supported open needs and possible approaches using scoped human feedback and independently verified performance. Replaying the same evidence reproduces the selection without executing work.
- Ask for clarification on uncertain inferred needs during imprint or after unexpected negative feedback. Skip rejected approaches and unanswered questions.

### Changed
- Use active Self settings for trait and fingerprint priors, compatibility and calibration bands, knowledge retention, chapter stages, metacognitive history, tick reflection severity and token refresh timing. Existing measurements and snapshot bounds are preserved.
- Reclassify capabilities and knowledge when thresholds change. Load the nested clients independently before host discovery.
- Register defaults once at load. Nested clients and timers now read the active Self settings through the native extension helper.
- Move `token_scope`, `rotation_enabled` and `rotation_buffer_days` to `extensions.agentic.self.identity.entra`. The shared tenant and RBAC policy stay with their providers.
- Read and write fingerprint state through named local Identity models and use the shared extension registry model for metacognition.
- Compare Mesh traits against the restored standalone personality. Private sessions keep separate profiles.
- Use the completed one-shot chat response for SelfTalk and accept the `prompt:` keyword for reflection enhancement.
- Calculate fractional load for integer tick budgets.
- Reflect on concrete questions and observations. Keep metric-only cycles local and support local reflection before a scoped narration request.
- Send reflection instructions and the prompt in a single `Legion::LLM.chat` request. Use the returned message for dreams and post-tick observations. Provider failures retain the mechanical fallback and programming errors remain visible.
- Define personality, partner, reflection and relationship weights in the extension settings. Changing a single signal’s positive weight now scales its effect on future measurements while preserving default scores and saved observations.
- Yield each scored outcome to an optional `method_competence` block so callers can cite the exact trials that contributed to the returned scores.
- Read validated learning limits, evidence thresholds, score weights and tick scales from `extensions.agentic.self`. Existing defaults, scoped ownership checks and snapshot formats remain unchanged. Tighter retention limits apply on the next write.
- Use Affect’s initiative drive helper for scoped clarification decisions.
- Replay initiative receipts through Learning’s stateless helper. Each decision uses only the supplied agent, partner and project.
- Use scoped GAIA tracker reads and writes for relationship arcs. Skip missing or revoked identities, isolate agents and keep changes made during a flush.
- Restore standalone snapshots with the `data:` keyword. Invalid private session snapshots raise
  `Legion::Extensions::Agentic::Self::InvalidSnapshot` before replacing state.

## [0.1.18] - 2026-12-18
### Added
- Isolated agent and partner sessions learn from completed tick measurements. Their private snapshots restore personality, behavioral baselines, and reflection history without reading the node fingerprint.
- `Legion::Extensions::Agentic::Self.method_competence` replays attributed method outcomes into independent capability estimates.

### Fixed
- The snapshot bridge restores live state. Numeric predictions retain their probability when scoring calibration.
- An empty profile has no dominant trait. Repeating the first measured sample no longer produces false drift against default values.
- Test standalone identity persistence on a fresh SQLite database with the shipped migration. Retain format-2 variance statistics and convert earlier deviation scales once. Each save commits the model and entropy history together.
- Refresh metacognition immediately on tick or subsystem evidence, and rediscover extensions when an architecture overview expires.

## [0.1.17] - 2026-12-16
### Fixed
- Normalize identity entropy by standard deviation and maintain variance correctly, reducing false impersonation detections.
- Version persisted identity statistics and transactionally convert legacy deviation scales without resetting identity state.

## [0.1.16] - 2026-10-29
### Fixed
- Refresh metacognitive snapshots immediately when new tick or subsystem observations arrive instead of hiding them behind the cache TTL.
- Refresh expired architecture overviews through normal introspection so newly loaded extensions appear in architecture change history.

## [0.1.15] - 2026-07-16
### Added
- Per-partner identity fingerprint models: `CognitiveFingerprint` runner now accepts `partner_identity:` on all methods, routing each partner to an isolated `FingerprintEngine` instance via an in-memory registry.
- `erase_partner!(identity:)` removes the fingerprint model for a given partner identity; returns `{erased: true/false, identity:}`.
- `tracked_partners` returns the list of partner identities currently held in the registry.

## [0.1.14] - 2026-05-07
### Fixed
- Identity fingerprint save now warns and returns false if local persistence disconnects after previously being available.
- Reflection health now updates trust drift and mode-pattern category scores from tick results.
- Reflection LLM enhancer rejects arbitrary extra keyword arguments instead of forwarding them.

## [0.1.13] - 2026-04-22
### Added
- Module-level snapshot methods (`personality_snapshot`, `reflection_snapshot`, `restore_personality`, `restore_reflections`) enabling memory↔self bridge for snapshot save/restore
- RelationshipArc documented in CLAUDE.md
### Fixed
- Faraday moved from development to runtime dependency (was causing LoadError in production)
- NarrativeSelf `record_episode` renamed to `record_narrative_self_episode` to resolve collision with NarrativeIdentity
- Silent rescue blocks in vault_secrets, self_model, relationship_arc now log errors

## [0.1.12] - 2026-04-15
### Changed
- Set `mcp_tools?`, `mcp_tools_deferred?`, and `transport_required?` to `false` — internal cognitive pipeline extension

## [0.1.11] - 2026-03-31

### Fixed
- `ArcEngine#to_h` now returns the last computed `relationship_health` score instead of always nil; `relationship_health()` caches result in `@last_health`
- `ArcEngine#arc_state_hash` now includes `milestones_today` key (milestones with `created_at` matching today in local time)
- `SelfTalk::Runners::SelfTalk#stub_turn_content` replaced by `mechanical_turn_content` backed by `VOICE_BANK` — produces real, meaningful content for critic/advocate/explorer/pragmatist voices; unknown types fall back to `VOICE_BANK_GENERIC`
- `SelfTalk::Runners::SelfTalk#generate_summary_for_dialogue` replaces static "Dialogue concluded" fallback with `mechanical_summary` — includes turn count, voices, and dominant position
- `Identity::Runners::Entra#rotate_client_secret` now emits a `Legion::Logging.warn` when `rotation_enabled: true` but Graph API rotation is not yet implemented, and returns `action_required` with instructions instead of a silent error

## [0.1.10] - 2026-03-31

### Added
- RelationshipArc sub-module for Phase C relational intelligence
- Constants: chapters, milestone types, health weights, chapter thresholds
- Milestone: typed data class with UUID, significance clamping, serialization
- ArcEngine: chapter progression, milestone tracking, relationship health, Apollo Local persistence
- RelationshipArc runner: record_milestone, update_arc, arc_stats with NarrativeIdentity episode stamping

## [0.1.9] - 2026-03-31

### Added
- add `PARTNER_SIGNAL_MAP` and `PARTNER_SIGNAL_THRESHOLD` constants to Personality::Helpers::Constants for partner-specific OCEAN nudges (weight 0.2 per signal)
- add `TraitModel#apply_partner_signals` to nudge extraversion, agreeableness, openness, and conscientiousness from partner engagement patterns; signals below threshold (0.3) are ignored
- wire partner signal extraction into `PersonalityStore#update` via `tick_results[:social]` reputation data (engagement frequency, direct address ratio, content diversity, consistency)
- add 16 specs covering PARTNER_SIGNAL_MAP entries, threshold gating, multi-signal application, and no observation_count side-effect

## [0.1.8] - 2026-03-30

### Fixed
- fix `NoMethodError: undefined method 'local_data_connected?'` in Identity::Fingerprint by including `Legion::Data::Helper` and adding `respond_to?` guard in `local_available?`

## [0.1.7] - 2026-03-30

### Changed
- update to rubocop-legion 0.1.7, resolve all offenses

## [0.1.6] - 2026-03-26

### Changed
- fix remote_invocable? to use class method for local dispatch

## [0.1.5] - 2026-03-23

### Changed
- route llm calls through pipeline when available, add caller identity for attribution

## [0.1.4] - 2026-03-23

### Fixed
- Fix Style/RedundantParentheses on beginless ranges in Anchor constants

## [0.1.3] - 2026-03-23

### Changed
- Pipeline-aware LlmEnhancer in Reflection sub-module

## [0.1.2] - 2026-03-22

### Changed
- Add legion-cache, legion-crypt, legion-data, legion-json, legion-logging, legion-settings, legion-transport as runtime dependencies
- Replace direct Legion::Logging calls with injected log helper in all runners that include Helpers::Lex
- Update spec_helper with real sub-gem helper stubs replacing hand-rolled Legion::Logging and Helpers::Lex stubs

## [0.1.1] - 2026-03-18

### Changed
- Enforce SUBSYSTEM_TYPES validation in Architecture::ArchitectureEngine#register_subsystem (raises ArgumentError)
- Enforce CONNECTION_TYPES validation in Architecture::ArchitectureEngine#create_connection (raises ArgumentError)
- Enforce EPISODE_TYPES validation in NarrativeIdentity::NarrativeEngine#add_episode (returns nil)
- Enforce THEME_TYPES validation in NarrativeIdentity::NarrativeEngine#add_theme (returns nil)

## [0.1.0] - 2026-03-18

### Added
- Initial release as domain consolidation gem
- Consolidated source extensions into unified domain gem under `Legion::Extensions::Agentic::<Domain>`
- All sub-modules loaded from single entry point
- Full spec suite with zero failures
- RuboCop compliance across all files
