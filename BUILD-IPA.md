# Building Tendies Studio for iPhone

Commit the extracted files, not the source ZIP. Put codemagic.yaml, project.yml, Sources/, scripts/, and .github/ at the top level of the repository. Do not mix this project with another app in the same folder.

GitHub Actions (does not need Codemagic): Actions > Build iPhone IPA > Run workflow. The workflow file must be present on the default branch. After a successful run, open Artifacts > TendiesStudio-unsigned, download and unzip it, and take TendiesStudio-unsigned.ipa.

Codemagic: Start new build > choose the branch with these files > Tendies Studio (unsigned IPA). Use workflow ID studio-ios for new API integrations. Older triggers using tendies-maker-unsigned run exactly the same Tendies Studio build. If the YAML cannot be found, confirm the repository and branch in Codemagic and check that codemagic.yaml is visible in the root of that branch on GitHub.

On a Mac with Xcode: bash scripts/build-ipa.sh. Both CI paths use this same build script.

The IPA is unsigned. Normal iOS signing is required for installation on an iPhone. System passcode buttons are not modified by Tendies Studio.
