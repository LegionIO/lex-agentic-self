# lex-agentic-self

Domain consolidation gem for self-model, identity, metacognition, and self-awareness. Bundles 17 sub-modules into one loadable unit under `Legion::Extensions::Agentic::Self`.

## Overview

**Gem**: `lex-agentic-self`
**Version**: 0.1.33
**Namespace**: `Legion::Extensions::Agentic::Self`

## Sub-Modules

| Sub-Module | Purpose |
|---|---|
| `Self::Identity` | Behavioral fingerprint (6 dimensions, entropy anomaly) + Entra ID binding |
| `Self::Metacognition` | Second-order self-model — discovers loaded extensions, maps capabilities |
| `Self::MetacognitiveMonitoring` | Continuous confidence calibration, feeling-of-knowing |
| `Self::SelfModel` | Stable beliefs about capabilities, limitations, and values |
| `Self::SelfTalk` | IFS-inspired inner dialogue — typed turns before action |
| `Self::Reflection` | Post-tick meta-cognitive analysis — seven categories, EMA health scores |
| `Self::NarrativeArc` | McAdams narrative arc — beats, tension, resolution |
| `Self::NarrativeIdentity` | McAdams narrative identity — the agent's life story |
| `Self::NarrativeSelf` | Minimal self vs. narrative self; autobiographical episode recording |
| `Self::Architecture` | Meta-layer graph of cognitive subsystems — bottleneck detection |
| `Self::Fingerprint` | Unique cognitive style profile |
| `Self::Anchor` | Stable cognitive anchor points |
| `Self::Agency` | Sense of agency — authorship detection |
| `Self::Personality` | Big Five OCEAN trait model |
| `Self::Anosognosia` | Unawareness of own deficits |
| `Self::DefaultModeNetwork` | DMN analog — active during self-referential processing |
| `Self::RelationshipArc` | Tracks relationship milestones and bond progression with other agents; stamps NarrativeIdentity episodes on milestone events |

Reflection and SelfTalk use the canonical `Legion::LLM.chat` operation once per
assisted operation. Each request includes the system prompt and service identity,
leaves registered tool selection to Legion LLM, and sets `debate: false`.
Reflection accepts a `prompt:` keyword. Both helpers read `response.message[:content]`
only from a completed assistant response with an `end_turn` or `stop_sequence`
stop. Completed server tool records may accompany the final answer; pending client
tool calls and tool result contents are never treated as human evidence. The runners
keep local results when the service is stopped or a reply is missing, partial,
filtered or unusable. Exceptions from
readiness checks, routing and providers propagate to the caller.

Dream reflection accepts screened text in `dream_results[:evidence]`. Counts
and raw phase records stay local. With `enhance: false`, Self selects a concrete
question and check locally, leaving the model request to Language for narration.
The limits under `extensions.agentic.self.reflection` are `dream_item_limit`
(four items per field) and `dream_item_bytes` (768 per item). Both can be reduced.

## Learning in a private session

The host creates one session per durable agent and authenticated partner. Keep that
object for the lifetime of the relationship, or restore its last private snapshot
before accepting another tick. Each call to `session` creates independent state.

```ruby
require 'legion/extensions/agentic/self/session'

session = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'principal-a')
observations = { communication_cadence: 0.3 }
tick = { working_memory_integration: { curiosity_intensity: 0.9, active_count: 8 } }

session.check_entropy(observations: observations) # deferred until a baseline exists
session.observe_tick(tick_results: tick, observations: observations)
session.reflect(tick_results: tick)
saved = Legion::JSON.dump(session.snapshot)

resumed = Legion::Extensions::Agentic::Self.session(agent_id: 'agent-a', identity: 'principal-a')
resumed.restore(snapshot: Legion::JSON.load(saved))
resumed.personality_profile[:observations] # => 1
```

Provide normalized values between zero and one for observed identity dimensions.
Check drift before training on each new sample. Failed or skipped phases and
missing observations provide no evidence. Drift is descriptive and grants no
authority. Session reflection uses numeric measurements locally. Session snapshots
carry a scope digest, bounded histories and model state. The host owns private
storage, deduplication, revocation and erasure. The unscoped memory bridge and Mesh personality
comparisons share the node profile. They cannot read or overwrite private sessions. Invalid saved state raises
`Legion::Extensions::Agentic::Self::InvalidSnapshot` during session restoration
and leaves the live session intact.

For method selection, supply confirmed outcomes from one owner and task context,
oldest first. The caller chooses which methods are eligible and authorized.

```ruby
Legion::Extensions::Agentic::Self.method_competence(outcomes: [{ method: 'run_checks', success: true }])
# => { 'run_checks' => { competence: 0.55, attempts: 1, successes: 1 } }
```

By default, replay uses the latest 200 entries and up to 100 distinct method labels. Only
boolean outcomes and lowercase method identifiers of up to 64 characters count.
The default estimate starts from 0.5 for each method on each replay.
An optional block receives each scored outcome in chronological order. A caller
can collect its evidence ID without repeating the history and method filters.
The returned scores are the same with or without the block.

## Choosing an initiative

Executive supplies unresolved needs and the approaches available for each one.
Self ranks them in the current agent, partner and project scope. With the same
options, one partner's history may favor drafting an answer while another's
may favor a checklist. Matching identifiers alone never improve a score.

```ruby
require 'legion/extensions/agentic/self/initiative'

proposal = Legion::Extensions::Agentic::Self.choose_initiative(
  agent_id: agent_id, identity: partner_digest, generation: relationship_digest,
  needs: plan[:needs], history: plan[:history], imprint: imprint
)
```

The default limits allow 32 needs with up to 16 ordered method tokens per need and 128
chronological events. Each need and event must carry the scope digest supplied by
Executive. Self requires at least one explicit observation or two independent
reports of an inferred need. Raw topic wording never enters the scoring calculation.

Callers may supply a separate optional `questions:` Array of system-originated wonder
proposals. Its rows carry exactly `id`, `kind`, `source`, `explicit`, `evidence_ids`,
`scope`, `domain`, `focus`, `status`, `priority`, `options`, `clarifying_options` and
`subject`. The subject carries `kind: 'wonder'`, a canonical UUID `wonder_id`, the
matching `domain` and up to 64 distinct ASCII `source_trace_ids` of 1–128 bytes.
Question IDs hash `[scope, 'wonder', wonder_id]`; focus hashes `['wonder', wonder_id]`
using SHA-256 of `Legion::JSON.dump`. Questions require `kind: 'question'`,
`source: 'system'`, `explicit: false`, `evidence_ids: []`, `status: 'proposed'` and
priority in `(0, 1]`. They share the 32-candidate bound with needs, use the same
scoring and abstention rules, and retain the exact subject on selection with a
cold reason of `supported_question`. Empty traces leave support unknown. Source
traces supply no human rating or technical check. Duplicate question roots or
IDs across inputs are rejected. Ordinary `needs:` still rejects generated rows.

Learning’s `Legion::Extensions::Agentic::Learning::OutcomeListener::Helpers::InitiativeAttempts.replay` matches each
check to an attempt within this call’s scope. Only a successful check can receive
a human benefit grade. The latest grade replaces earlier feedback on that attempt.
Synapse estimates benefit with a neutral prior. A report on the same topic has
more weight than all other topics in that domain combined. Self estimates
technical competence separately. The score multiplies priority, estimated benefit
and competence. Affect can give a tagged clarification option up to 5% additional
weight for an early inference or a surprising rejection. Coldstart measures the
remaining imprint window from this partnership's accepted interactions.

The latest direct rejection excludes that approach for the topic. An unanswered
question earns no grade and is withheld from repetition. Equal scores normally retain the
caller's relevance order. The result is a proposal or an abstention with evidence
IDs and scores. Executive retains ownership of work, withdrawal and authorization.

Method scores include a `pattern` measured from consecutive human judgments
after successful checks in this domain. The default personality settings use
the latest ten reports and require at least five. The comparison
count is one less than the number of reports. Consistency is the fraction of
neighboring judgments that agree. Insufficient data reports `unavailable`
without a consistency value.

If score, benefit and technical record tie within one need, a permitted
clarification can win with higher consistency, a helpful majority and a
helpful latest report. This rule preserves explicit preferences and current
topic feedback. It uses the same retained, scoped outcomes after restart
and creates no separate history. Setting the clarification weight or
partner consistency weight to zero disables the tie-break.

### Choosing a question during imprinting

GAIA supplies current decisions after checking the person's consent, project,
relevance and Social's contact policy. Use the existing initiative entry point.

```ruby
decision = Legion::Extensions::Agentic::Self.choose_clarification(
  agent_id: agent_id, identity: partner_digest, generation: partnership_scope,
  imprint: imprint, candidates: authorized_candidates
)
```

Each candidate carries the matching `agent_id`, `identity` and `scope`, an
opaque fact `id`, `kind`, `source`, `evidence_ids`, `confidence`, `relevance`,
`unresolved`, `supported` and `reason`. A `reference_choice` for an established
need or opportunity takes priority when an approved reference matches it.
For `needs_confirmation` or `conflicting_values`, a single human observation
can justify asking for clarification. The existing evidence thresholds for
acting on a need still apply. Relevance, confidence and Affect's imprint
bonus rank choices within each group.

The result contains `status: :selected` and one fact ID, or `status: :abstained`
and a reason. Self keeps no text and sends no messages. The host owns the
question, delivery, review and any subsequent action. Set
`extensions.agentic.self.initiative.clarifications_enabled` to `false` to
disable these selections. The Self default is `true`. Selection independently requires
`extensions.coldstart.enabled` to be exactly `true`. Published Coldstart 0.1.7
provides the required imprint APIs but leaves that setting unset: enable it through
the normal native configuration when clarification is wanted. Missing, `false` and
nonboolean values keep selection disabled, and ending the active imprint stops it.
Passing `enabled:` to the chooser cannot override the native setting. Self resolves Coldstart
from the declared gem dependency; development no longer selects a sibling checkout.

### Selecting a dream check

With `enhance: false`, `reflect_on_dream` can add a `proposal` to its
mechanical result. It identifies the first eligible `next_checks` item or
an open `questions` item by its original zero-based index. Only the field
and index belong in the host handoff. The host verifies that the current
evidence and owner still match. Language then checks the position against
the final narration input. Self makes no model call in this mode.

## Saving relationship arcs

The RelationshipArc client keeps milestones in memory. Its serialization
methods are separate from the three client operations. Ordinary extension
discovery does not register an arc tracker. An explicit hosted export uses
GAIA’s private tracker API with the `bond` and `relationship_arc` tags
and the host’s agent and identity digests. A missing scope, a blocked identity
or a change of active agent prevents export and restoration. A delayed flush
acknowledgement leaves newer changes pending.

Standalone callers retain the original private record format and supply their
own store. For node fingerprints, Self owns named local Identity models using the native `legion-data` lifecycle and no-argument model binding. Self registers its existing migration when the host loads the extension. Existing legacy Array metadata retains its original standard-deviation representation; existing format-2 stores and fresh stores retain format 2. Writes are individually checked without transactions or rollback. A failed save returns false and may leave partial writes; retrying the same state completes those writes. Reads detect metadata changes but do not promise a coherent multirow snapshot. Private sessions skip node fingerprint persistence.

## Local execution and helper interfaces

Self disables fleet invocation and MCP exposure. Its five explicit timers remain local,
with their existing intervals, maintenance switches and task flags. Implementation
helpers live with their domain owners and are public Ruby methods; they do not become
additional runner operations. Positional inputs remain compatible and keyword APIs
accept extra context without forwarding caller overrides into inference requests.

Query profiles, graphs, statistics and narrative payloads retain their established
shapes. Action results use explicit success metadata where compatible. Personality's
legacy `updated` acknowledgement is retained; `changed` reports whether observations
actually changed the model. Closed or inactive dialogues cannot spend a turn-generation
request or claim a stored turn.

## Reading Self logs

Look under `[agentic][self]` for actor, runner and session events. Debug
entries show eligible needs, observed attempts, comparisons and abstention
reasons. Info records distinguish a chosen initiative from a submitted or
completed job. Self proposes the work and the host owns its execution.

Reflection logs show the counts by category that passed the evidence checks.
Immediately before a chat, Reflection and SelfTalk emit one `unknown` event
with `action=gaia_llm_call`, `source=lex-agentic-self`, the operation name and
`api=chat`. The `input_bytes` field measures the message and `system_bytes`
measures the system prompt separately. Counts describe the admitted evidence,
monitors or dialogue turns. Local decisions and skipped requests emit no call
event. A failed request still counts as one attempted call. A completed
reply records the stripped response size and elapsed milliseconds. A warning
indicates an incomplete reply or a failed call. A mechanical reflection may
still supply a check without a model call. Maintenance logs distinguish actor
admission from direct calls and report the counts scanned, skipped and refreshed.

## Learning settings

Set overrides under `extensions.agentic.self`. The same settings apply in the
host and in standalone sessions. Self registers [the extension defaults](lib/legion/extensions/agentic/self/settings.rb)
on load, including when a session starts before extension discovery. Each operation
reads the active profile through the native settings helper. Partial overrides
survive reload, and parallel requests can use independent overlays.
The example below requires three independent reports for an inferred need,
disables the clarification bonus, and shortens the method replay window.

```yaml
extensions:
  agentic:
    self:
      initiative:
        min_inferred_support: 3
        clarification_weight: 0.0
      competence:
        max_history: 80
        calibration_alpha: 0.15
        max_knowledge_domains: 20
        confidence_thresholds:
          high: 0.75
      metacognition:
        snapshot_ttl: 0
        max_snapshots: 10
      tick_metrics:
        mesh_scale: 30
      personality:
        default_trait_value: 0.45
        signal_weights:
          curiosity_intensity: 0.2
        partner_weights:
          partner_engagement_frequency: 0.1
      relationship_arc:
        chapter_stages:
          developing: established
```

| Section | Default behavior and limits |
| --- | --- |
| `initiative` | `max_needs` 32, `max_history` 128, `max_options` 16 and `max_support` 64 are ceilings. `min_explicit_support` starts at 1 and `min_inferred_support` at 2. Both can increase up to `max_support`. `clarification_weight` scales Affect's bonus from 0 to 1. |
| `competence` | Keep up to 200 recent outcomes and 100 method labels. `initial` 0.5 must sit between `floor` 0.05 and `ceiling` 0.99. `calibration_alpha` 0.1 controls the effect of each measured outcome. The state cutoffs are 0.2, 0.5 and 0.8. |
| `identity` | New dimensions use `initial_mean` 0.5 and `initial_variance` 0.1. `empty_entropy` is 0.5. `observation_alpha` 0.1 updates the measured baseline. Entropy uses `minimum_sigma` 0.1 and `deviation_scale` 3.0. `low_entropy` 0.2 and `high_entropy` 0.7 define the normal range. Maturity changes at 10, 100 and 1,000 observations. |
| `metacognition` | `max_snapshots` 50, `snapshot_ttl` 30 seconds, `history_limit` 10, `health_trend_limit` 20 and `active_drive_limit` 3. Registry entries start at `initial_health_score` 1.0. Scores below `health_thresholds.fair` 0.4 count as degraded. |
| `tick_metrics` | Counts reach a full signal at 10 novel items, 20 mesh messages, 10 empathy models or 5 conflicts. `partner_message_minimum` defaults to 1. |
| `personality` | `default_trait_value` 0.5 seeds new profiles and supplies missing comparison traits. `compatibility_thresholds` controls the comparison label. `trait_alpha` 0.02 controls smoothing. `formation_threshold` defaults to 100 observations. `signal_weights` and `partner_weights` accept only known signal names. Partner measurements must exceed `partner_signal_threshold` 0.3. |
| `reflection` | `enhance` defaults to `true`: eligible reflection and dream calls use canonical Legion LLM enrichment. Set it to `false` to retain mechanical reflection; an explicit `enhance: false` call remains a one-call opt-out. `initial_category_score` 1.0 applies to unmeasured categories. `drop_thresholds` and `severity_weights` control severity. `recent_limit` defaults to 10 items. Monitor cutoffs and `health_weights` control local reflection and health. Keep at most 100 reflections and 20 measurements. `trend_samples` defaults to 5. |
| `relationship_arc` | Use relative `health_weights`, up to 200 milestones and chapter thresholds of 3, 10 and 25 milestones. The default `chapter_stages` are forming, established and deep. `health_baselines` supply missing measurements. |

In `competence`, `confidence_thresholds` sets the low, moderate, high and very high
cutoffs for both capabilities and knowledge domains. Strengths exceed the high
cutoff and weaknesses fall below the low cutoff. `calibration_thresholds` sets
the maximum mean error for excellent, good, fair and poor calibration. Updated
bands reclassify measured evidence immediately.

`max_knowledge_domains` defaults to 50. `initial_depth` and `initial_breadth` start
at zero. `knowledge_thresholds` controls transitions to aware, familiar and expert
at 0.2, 0.5 and 0.8 respectively. The familiar threshold also determines whether
the agent knows the domain. `knowledge_gap_threshold` marks depths below 0.3 by
default. Lowering the capacity preserves existing domains.

Each relationship chapter requires both its milestone count and its bond stage.
Stage requirements must follow the order initial, forming, established and deep.
Adjacent chapters may require the same stage. A higher requirement leaves an
already reached chapter intact.

[Self’s settings file](lib/legion/extensions/agentic/self/settings.rb) defines the default
weights. Signal names, trait directions and snapshot limits stay fixed. For each trait,
Self computes a weighted average of the observed signals. It scales the smoothing step
by their combined weight relative to the same signals at default weights. The step
cannot exceed one. A zero weight skips that signal.

For example, lowering `partner_engagement_frequency` from 0.2 to 0.1 halves the change
in extraversion when it is the only signal for that trait. Earlier observations keep
their recorded values. Reflection and relationship health use relative weights
normalized by their sum.

Zero disables new knowledge domains, metacognitive snapshot retention or a
result list when applied to its respective limit. A zero snapshot lifetime
forces a fresh introspection. Learning windows require positive integers.
Fractional weights must be
finite and between zero and one, with at least one positive entry per group.
Thresholds must remain ordered. Invalid settings raise `ArgumentError`.
A tighter limit on initiative history rejects an oversized request in full, so
a refusal cannot fall out of consideration. Existing snapshots retain their
schema and original read limits. Shorter history limits apply on the next write
to each history. Configuration cannot change owner matching, eligible tick
fields, receipt validation, rejection handling or private-session model opt-outs.

## Identity maintenance

Move `token_scope`, `rotation_enabled` and `rotation_buffer_days` from
`identity.entra` to `extensions.agentic.self.identity.entra`. The default token
scope is `https://graph.microsoft.com/.default`. Rotation starts disabled and
the warning window defaults to 30 days. A zero-day window is valid. The tenant
ID stays at `identity.entra.tenant_id`. The optional RBAC provider owns
`rbac.entra.group_map` and `rbac.entra.default_role`. Without that provider,
Self uses `standalone_role`, which defaults to `governance-observer`.

A provider-supplied expiry takes precedence over `token_ttl`, which defaults to
3,600 seconds when the provider omits the expiry. `token_refresh_buffer` defaults
to 300 seconds. Set it to zero to refresh only after expiry.

Identity credentials retain the logical KV v2 address
`secret/data/legion/workers/{worker_id}/entra` on the existing `secret` mount.
The selected native Crypt session supplies the cluster and Vault namespace.
Store, read and delete use that same address, independently of `crypt.vault.kv_path`;
rejected deletion returns `false`. No credentials are migrated or copied.

Both Auth/identity-maintenance timers default to off. In `extensions.agentic.self.identity.entra`, set
`rotation_enabled` to `true` to schedule credential refresh or
`orphan_check_enabled` to `true` to schedule orphan checks. Each switch
controls only its own timer. `credential_refresh_interval` and
`orphan_check_interval` accept positive whole seconds. Each timer requires
connected Data at startup and rechecks its permission and connection before
each run. Direct calls to the maintenance runners remain available. Graph
rotation still requires manual administration.

An orphan check can pause a local worker when the application or owner
lookup returns HTTP 404, or when a successful owner lookup explicitly
reports a disabled account. Denied, throttled and transient failures leave
the worker unchanged.

## Actors

Configure positive whole seconds under `extensions.agentic.self`. Each actor
reads its interval when the host instantiates it. Changing an interval does
not enable an Identity operation. A malformed interval raises during
instantiation and disables that timer for the process lifetime; correct the
setting and restart the host.

| Actor | Setting | Default seconds |
|---|---|---:|
| `DefaultModeNetwork::Actor::Idle` | `default_mode_network.idle_interval` | 30 |
| `NarrativeIdentity::Actor::NarrativeDecay` | `narrative_identity.decay_interval` | 600 |
| `SelfTalk::Actor::VolumeDecay` | `self_talk.volume_decay_interval` | 300 |
| `Identity::Actor::CredentialRefresh` | `identity.entra.credential_refresh_interval` | 21,600 (disabled) |
| `Identity::Actor::OrphanCheck` | `identity.entra.orphan_check_interval` | 14,400 (disabled) |

## Dependencies

The gem requires `legion-cache`, `legion-crypt >= 1.6.2`, `legion-data >= 1.11.24`, `legion-json`, `legion-llm >= 0.16.41`, `legion-logging >= 1.5.0`, `legion-settings >= 1.4.5`, `legion-transport` and `faraday ~> 2.0` (for Identity Microsoft Graph API calls). Loading a standalone client does not start the LLM service. Readiness failures propagate to the caller; an offline service keeps the mechanical dialogue and reflection paths available. Canonical requests retain their system prompt and service identity, allow the core's registered tools, disable debate, and accept only completed assistant text.

Published core 0.16.41 provides the canonical chat and typed response contract used here. Self does not request `tool_choice: none`; core owns eligible tool offers, execution and bounded rounds. Self consumes final assistant text without interpreting tool output as a human witness.

Local fingerprint persistence requires native no-argument named-model binding across store shutdown/reopen. Data 1.11.23 requires a database argument and cannot provide that binding contract. Published Data 1.11.26 provides the native binding used by this release.

Initiative selection uses `lex-agentic-affect`, `lex-agentic-learning`,
`lex-coldstart` and `lex-synapse` through their local calculation APIs. Coldstart 0.1.7
reads `extensions.coldstart` to determine how many accepted observations count toward imprint.

## Installation

```ruby
gem 'lex-agentic-self'
```

## Development

```bash
bundle install
mkdir -p tmp
bundle exec rspec --format json --out tmp/rspec_results.json --format progress --out tmp/rspec_progress.txt
bundle exec rubocop
```

## License

MIT
