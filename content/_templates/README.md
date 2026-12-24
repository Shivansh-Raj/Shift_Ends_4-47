# Content templates

Copy a template into `content/<kind>/` and rename the id. Every field is explained in its `_doc`.
The schemas are **v0** (from `docs/office/PLAN.md` §3). They are finalised, and enforced by the validator, as each engine lands:
tasks in Phase 3, policies in Phase 4, mail and calendar in Phase 5, meetings and encounters in Phase 8, anomalies in Phase 9.
Until then the validator only checks JSON syntax, `_doc` presence and id prefixes.
