# RunOrRaise Tabs

This local companion lets the RunOrRaise macOS launcher list and focus open VS Code text editors. Install the VSIX in VS Code, reload existing windows, then press Command-Shift-Space and Tab in RunOrRaise.

Each window answers requests over its own Unix socket in the private directory `~/.run-or-raise`. It returns tab labels, project and relative path information, and temporary IDs. It never sends file contents. Only tabs that are already open can be selected. Disable or uninstall this extension to stop sharing tabs.
