# lex-agentic-self

Domain consolidation gem for self-model, identity, metacognition, and self-awareness. Bundles 17 sub-modules into one loadable unit under `Legion::Extensions::Agentic::Self`.

## Sub-Modules

| Sub-Module | Purpose | Runner Methods |
|---|---|---|
| `Self::Identity` | Behavioral fingerprint (6 dimensions, entropy anomaly) + Entra ID binding | `identity_status`, `credential_refresh_cycle`, `check_orphans` |
| `Self::Metacognition` | Second-order self-model — discovers loaded extensions, maps capabilities | `introspect`, `list_extensions` |
| `Self::MetacognitiveMonitoring` | Continuous confidence calibration, feeling-of-knowing | `monitoring_report`, `calibration_report` |
| `Self::SelfModel` | Stable beliefs about capabilities, limitations, and values | `self_model_stats`, `add_self_capability` |
| `Self::SelfTalk` | IFS-inspired inner dialogue — typed turns before action | `self_talk_status`, `start_dialogue`, `generate_voice_turn`, `conclude_dialogue` |
| `Self::Reflection` | Post-tick meta-cognitive analysis — seven categories, EMA health scores | `reflect`, `reflect_on_dream`, `reflection_stats` |
| `Self::NarrativeArc` | McAdams narrative arc — beats, tension, resolution | `create_arc`, `arc_report` |
| `Self::NarrativeIdentity` | McAdams narrative identity — the agent's life story | `identity_summary`, `record_episode` |
| `Self::NarrativeSelf` | Records autobiographical episodes and groups them by theme | `record_narrative_self_episode`, `recent_episodes`, `significant_episodes`, `episodes_by_type`, `create_thread`, `strongest_threads`, `timeline`, `self_summary`, `update_narrative_self`, `narrative_self_stats` |
| `Self::Architecture` | Meta-layer graph of cognitive subsystems — bottleneck detection | `cognitive_architecture_stats`, `architecture_graph_report` |
| `Self::Fingerprint` | Unique cognitive style profile | `fingerprint_status`, `verify_identity` |
| `Self::Anchor` | Stable cognitive anchor points | `anchor_status`, `create_anchor` |
| `Self::Agency` | Sense of agency — authorship detection | `agency_stats`, `record_mastery` |
| `Self::Personality` | Big Five OCEAN trait model | `personality_profile`, `update_personality` |
| `Self::Anosognosia` | Unawareness of own deficits | `anosognosia_status`, `register_deficit` |
| `Self::DefaultModeNetwork` | DMN analog — active during self-referential processing | `dmn_mode_status`, `trigger_wandering` |
| `Self::RelationshipArc` | Tracks relationships with other agents and records milestones as NarrativeIdentity episodes | `record_milestone`, `update_arc`, `arc_stats` |

## Metacognition Namespace Note

`Metacognition` lives at `Legion::Extensions::Agentic::Self::Metacognition`. `SelfModel.extension_loaded?` handles both flat and `Agentic::*` nested paths to detect loaded extensions regardless of layout.

## Actors

| Actor | Interval | Target Method |
|---|---|---|
| `Self::DefaultModeNetwork::Actor::Idle` | 30s | `DefaultModeNetwork#update_dmn` |
| `Self::Identity::Actor::CredentialRefresh` | 21600s by default | `Entra#credential_refresh_cycle` |
| `Self::Identity::Actor::OrphanCheck` | 14400s by default | `Entra#check_orphans` |
| `Self::NarrativeIdentity::Actor::NarrativeDecay` | 600s | `NarrativeIdentity#decay_themes` |
| `Self::SelfTalk::Actor::VolumeDecay` | 300s | `SelfTalk#decay_voices` |

## Key Architecture Notes

- `Self::NarrativeSelf#record_narrative_self_episode` is the canonical method name. It stores autobiographical episodes with `episode_type`, `domain`, `significance`, `emotional_valence`, and `tags`.
- `Self::RelationshipArc#record_milestone` automatically stamps a `NarrativeIdentity` episode when a relationship milestone is recorded (via `stamp_narrative_episode`). The cross-module dependency is guarded with `defined?`.
- `Self::Identity` uses the local database migration `20260316000030_create_fingerprint` and Faraday for Microsoft Graph API calls.
- `Self::SelfTalk` and `Self::Reflection` use `Legion::LLM::Helper` for one-shot requests. Read the completed response from `message[:content]`. Let the caller handle inference errors.

## Tick Integration

- `Self::Identity` maps to `identity_entropy_check` tick phase
- `Self::Reflection` maps to `post_tick_reflection` tick phase
