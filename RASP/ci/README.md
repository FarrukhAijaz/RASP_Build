# CI/CD

CI/CD pipeline definitions are future work (Milestone 4; see the [pipeline specification](../Script.md), section 7.5). This directory does not provide an implemented remote runner, credential provisioning, automated source promotion or ECU deployment.

Start with the [local installation/operator guide](../agents/README.md) and [test guide](../tests/README.md). Fake-supervisor/Node fixture tests check orchestration contracts without real MATLAB engineering execution; focused MATLAB tests and full approved MIL/SIL regression are separate validation tiers. A successful fixture suite is not license readiness, clean-clone delivery acceptance or a production-release approval.

Any future CI integration must provision the reviewed source inventory, LFS assets, licensed MATLAB/products and supported host tools, preserve isolated gate/evidence and approval boundaries, and respect the generic MCP publisher's individual-user/session policy. Do not expose the local dashboard or reuse an operator's MATLAB MCP session as a shared production service. No cloud provider or SATK installation is required for baseline local RASP.
