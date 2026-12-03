# Generated Models

Generated/updated `.slx` models produced by the Stage 4 model generator land here, under versioned output locations.

Each folder is named `<model>_v<specVersion>_<sourceHash8>` and holds the `.slx` model its `.sldd` data dictionary and, after Stage 5, the `.slmx` requirement link set.
The data dictionary is resolved through the MATLAB path, so later stages must `addpath` the folder named by `modelFolder` in
`artifacts/stage4/model_generation_manifest.json` before loading the model.

The AUTOSAR-configured derived copy of the model is produced by Stage 6 in `model/autosar/<same folder name>/`. It keeps the same model name so requirement links stay valid, which means only one of the two folders may be on the MATLAB path at a time. The Stage 4 model in this folder is never modified by Stage 6.
