# LLM tools

Browser automation, code navigation, searchable context, and persistent memory for Codex on macOS and Linux.

| Integration | Version | Use it for |
| --- | --- | --- |
| Playwright CLI | 0.1.25 | Navigate pages and test browser flows |
| Graphify | 0.9.124 | Explore code structure and dependencies |
| Context Mode | 2.2.4 | Process large outputs and search captured chat history |
| Graphiti MCP | 1.1.5 | Remember preferences and decisions across chats |
| Walkthrough | `f6e07b4` | Turn coding sessions into an HTML guide with source links |

## Install

```bash
git clone https://github.com/Mamdasn/llm-tools.git
cd llm-tools
bash install.sh all
```

To install one integration, use `playwright`, `graphify`, `context-mode`, `graphiti`, or `walkthrough` in place of `all`. Run as your regular user. System packages may request sudo.

Merge the generated MCP snippets into `~/.codex/config.toml` and reload Codex. Playwright and Walkthrough install their skills directly. For Context Mode, use the generated snippet or register the installed plugin for hooks and skills. When upgrading Context Mode, point Codex to the new installation path printed by the installer.

On your next Codex turn, try `$walkthrough Explain what changed in this PR.`

## Graphiti

Graphiti uses Codex CLI by default for extraction and reranking. Install a current Codex CLI and run `codex login` with your ChatGPT account.

To use Claude Code, install a current version, run `claude auth login` with your Claude account, and edit the `llm` section of `~/.local/share/graphiti-local/config.example.yaml` or your configured YAML file.

```yaml
llm:
  provider: claude
  model: sonnet
```

Restart Graphiti after changing providers. Graphiti uses the selected CLI for all inference and requires it to be signed in. It stores memory in FalkorDB and computes embeddings locally.

See the startup guide for status checks, Linux user services, and custom paths. [Startup guide](codex-mcp-autostart/README.md)

## Upstream

Apache-2.0 for Playwright CLI, Graphify, and Graphiti. [Playwright CLI](https://github.com/microsoft/playwright-cli) · [Graphify](https://github.com/Graphify-Labs/graphify) · [Graphiti](https://github.com/getzep/graphiti)

Elastic-2.0 for Context Mode. [Context Mode](https://github.com/mksglu/context-mode)

[Walkthrough](https://github.com/austeane/walkthrough)
