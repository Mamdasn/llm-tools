"""Restrict upstream Graphiti inference to Codex CLI and Claude Code."""

import importlib
import runpy
import sys
from pathlib import Path
from typing import Any

from codex_client import ClaudeClient, CLIClient, CLIRerankerClient, CodexClient
from local_embedder import LocalEmbedder
from graphiti_core.cross_encoder.client import CrossEncoderClient
from graphiti_core.embedder.client import EmbedderClient
from graphiti_core.llm_client.config import LLMConfig


def main() -> None:
    server_root = Path.cwd()
    sys.path.insert(0, str(server_root / 'src'))
    factories = importlib.import_module('services.factories')
    original_embedder = factories.EmbedderFactory.create

    def create_embedder(config: Any) -> EmbedderClient:
        if config.provider.lower() != 'llama_cpp':
            return original_embedder(config)
        return LocalEmbedder(model_path=config.model, dimensions=config.dimensions)

    def create_llm(config: Any) -> CLIClient:
        client = {'codex': CodexClient, 'claude': ClaudeClient}.get(config.provider.lower())
        if client is None:
            raise ValueError('Set llm.provider to codex or claude and choose a compatible llm.model.')
        return client(
            config=LLMConfig(
                model=config.model,
                small_model=config.model,
                max_tokens=config.max_tokens,
            )
        )

    def create_reranker(llm_config: Any, embedder_config: Any) -> CrossEncoderClient:
        client = create_llm(llm_config)
        # Upstream treats LLM factory errors as recoverable, but reranker errors are fatal.
        client.check_auth()
        return CLIRerankerClient(client=client)

    factories.LLMClientFactory.create = staticmethod(create_llm)
    factories.CrossEncoderFactory.create = staticmethod(create_reranker)
    factories.EmbedderFactory.create = staticmethod(create_embedder)
    runpy.run_path(str(server_root / 'main.py'), run_name='__main__')


if __name__ == '__main__':
    main()
