"""Integration tests for Atlas Cloud via boost's OpenAI-compatible proxy.

Requires ATLASCLOUD_API_KEY environment variable to be set.
"""

import os
import sys
import unittest
from unittest.mock import patch

import httpx

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'src'))

ATLASCLOUD_API_KEY = os.environ.get('ATLASCLOUD_API_KEY', '')
ATLASCLOUD_BASE_URL = 'https://api.atlascloud.ai/v1'
MODEL = 'deepseek-ai/deepseek-v4-flash'


@unittest.skipUnless(ATLASCLOUD_API_KEY, 'ATLASCLOUD_API_KEY not set')
class TestAtlasCloudIntegration(unittest.TestCase):
    """Integration tests verifying Atlas Cloud API connectivity."""

    def _headers(self):
        # Same headers mapper.list_downstream() sends to each backend.
        return {
            'Authorization': f'Bearer {ATLASCLOUD_API_KEY}',
            'Content-Type': 'application/json',
        }

    def test_models_endpoint_lists_models(self):
        # Boost discovers backend models through /models, so this must work.
        resp = httpx.get(f'{ATLASCLOUD_BASE_URL}/models', headers=self._headers(), timeout=30)
        resp.raise_for_status()
        model_ids = [m['id'] for m in resp.json()['data']]
        self.assertIn(MODEL, model_ids)

    def test_chat_completion(self):
        resp = httpx.post(
            f'{ATLASCLOUD_BASE_URL}/chat/completions',
            headers=self._headers(),
            json={
                'model': MODEL,
                'messages': [{'role': 'user', 'content': 'Say hello in one word.'}],
                'max_tokens': 200,
            },
            timeout=60,
        )
        resp.raise_for_status()
        content = resp.json()['choices'][0]['message']['content']
        self.assertTrue(len(content) > 0)

    def test_boost_auto_registers_atlascloud(self):
        env = os.environ.copy()
        env['HARBOR_ATLASCLOUD_API_KEY'] = ATLASCLOUD_API_KEY
        orig_config = sys.modules.get('config')
        try:
            with patch.dict(os.environ, env, clear=True):
                if 'config' in sys.modules:
                    del sys.modules['config']
                import config

                self.assertIn(ATLASCLOUD_BASE_URL, config.BOOST_APIS)
        finally:
            if orig_config is not None:
                sys.modules['config'] = orig_config


if __name__ == '__main__':
    unittest.main()
