"""Exercise the Claude Code adapter with CLI responses and no account credentials."""

import json
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import AsyncMock, patch

from graphiti_core.llm_client.config import LLMConfig

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'graphiti-local'))
from codex_client import ClaudeClient, CLIRerankerClient


class ClaudeInferenceTests(unittest.IsolatedAsyncioTestCase):
    async def test_claude_reranks_using_structured_cli_output(self):
        client = ClaudeClient(LLMConfig(model='sonnet'))
        response = {'subtype': 'success', 'structured_output': {'scores': [0.1, 0.9]}}
        run = AsyncMock(return_value=json.dumps(response).encode())
        with patch.object(client, '_run', run):
            ranked = await CLIRerankerClient(client).rank('capital of France', ['Berlin', 'Paris'])
        self.assertEqual(ranked, [('Paris', 0.9), ('Berlin', 0.1)])
        args, prompt, _ = run.await_args.args
        self.assertEqual(args[args.index('--model') + 1], 'sonnet')
        self.assertEqual(args[args.index('--tools') + 1], '')
        self.assertIn('scores', json.loads(args[args.index('--json-schema') + 1])['properties'])
        self.assertIn('capital of France', prompt)

    def test_missing_claude_login_fails(self):
        client = ClaudeClient(LLMConfig(model='sonnet'))
        status = subprocess.CompletedProcess([], 1, stdout='{"authMethod":"none"}')
        with patch.object(client, '_auth_status', return_value=status):
            with self.assertRaisesRegex(RuntimeError, 'claude auth login'):
                client.check_auth()


if __name__ == '__main__':
    unittest.main()
