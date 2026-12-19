# lex-agentic-self

Domain consolidation gem for self-model, identity, metacognition, and self-awareness. Bundles 17 sub-modules into one loadable unit under `Legion::Extensions::Agentic::Self`.

## Overview

**Gem**: `lex-agentic-self`
**Version**: 0.1.19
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
storage, deduplication, revocation and erasure. The unscoped memory bridge remains
separate from private sessions. Invalid saved state raises
`Legion::Extensions::Agentic::Self::InvalidSnapshot` during session restoration
and leaves the live session intact.

For method selection, supply confirmed outcomes from one owner and task context,
oldest first. The caller chooses which methods are eligible and authorized.

```ruby
Legion::Extensions::Agentic::Self.method_competence(outcomes: [{ method: 'run_checks', success: true }])
# => { 'run_checks' => { competence: 0.55, attempts: 1, successes: 1 } }
```

Replay uses the latest 200 entries and up to 100 distinct method labels. Only
boolean outcomes and lowercase method identifiers of up to 64 characters count.
The estimate starts from 0.5 for each method on each replay.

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

Pass up to 32 needs with up to 16 ordered method tokens per need and 128
chronological events. Each need and event must carry the scope digest supplied by
Executive. One explicit observation or two independent reports of an inferred
need are required. Raw topic wording never enters the scoring calculation.

Learning’s `OutcomeListener::Helpers::InitiativeAttempts.replay` matches each
check to an attempt within this call’s scope. Only a successful check can receive
a human benefit grade. The latest grade replaces earlier feedback on that attempt.
Synapse estimates benefit with a neutral prior. A report on the same topic has
more weight than all other topics in that domain combined. Self estimates
technical competence separately. The score multiplies priority, estimated benefit
and competence. Affect can give a tagged clarification option up to 5% additional
weight for an early inference or a surprising rejection. Coldstart measures the
remaining imprint window from this partnership's accepted interactions.

The latest direct rejection excludes that approach for the topic. An unanswered
question earns no grade and is withheld from repetition. Equal scores retain the
caller's relevance order. The result is a proposal or an abstention with evidence
IDs and scores. Executive retains ownership of work, withdrawal and authorization.

## Actors

- `Self::DefaultModeNetwork::Actors::Idle` — interval actor, activates DMN during idle periods
- `Self::Identity::Actors::CredentialRefresh` — interval actor, refreshes Entra ID credentials
- `Self::Identity::Actors::OrphanCheck` — runs every 14400s (4hr), checks for orphaned workers
- `Self::NarrativeIdentity::Actors::NarrativeDecay` — interval actor, decays narrative identity strength
- `Self::SelfTalk::Actors::VolumeDecay` — runs every 300s, decays inner voice volumes

## Dependencies

Runtime: `legion-cache`, `legion-crypt`, `legion-data`, `legion-json`, `legion-logging`, `legion-settings`, `legion-transport`, `faraday ~> 2.0` (for Identity Microsoft Graph API calls).

Initiative selection uses `lex-agentic-affect`, `lex-agentic-learning`,
`lex-coldstart` and `lex-synapse` through their local calculation APIs.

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
