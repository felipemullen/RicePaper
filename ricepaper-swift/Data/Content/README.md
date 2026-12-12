# Lightweight content inputs

`Source/core6k.csv` and `Source/WordLists/*.list` are copies of the original user-authored files from the legacy RicePaper.Lib/Content directory. Authorship/reuse was confirmed by the user during port planning. The originals in the legacy repository are untouched.

The Swift project owns these pipeline inputs so content import does not depend on another checkout. Run `python3 Tools/Content/import_content.py` from the Swift project to produce:

- `RicePaper/Resources/content.json`: lightweight normalized app vocabulary/lists.
- `Data/Content/content-audit.json`: provenance, normalization policy, counts, and existing recorded input hashes; not an app resource.

The reorganization preserves the source bytes and existing provenance records; it did not regenerate or validate the content. Only normalized JSON is referenced by the app's resource phase. Raw CSV/lists and full JMdict remain outside the app bundle.
