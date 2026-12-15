"""Integration tests for Atlara via boost's OpenAI-compatible proxy.

Requires ATLARA_API_KEY environment variable to be set.
"""

import os
import sys
import json
import unittest
import urllib.request
from unittest.mock import patch

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'src'))

ATLARA_API_KEY = os.environ.get('ATLARA_API_KEY', '')
ATLARA_BASE_URL = 'https://api.atlara.ai/v1'


@unittest.skipUnless(ATLARA_API_KEY, 'ATLARA_API_KEY not set')
class TestAtlaraIntegration(unittest.TestCase):
    """Integration tests verifying Atlara API connectivity."""

    def _get(self, path):
        req = urllib.request.Request(
            f'{ATLARA_BASE_URL}{path}',
            headers={'Authorization': f'Bearer {ATLARA_API_KEY}'},
        )
        return json.loads(urllib.request.urlopen(req, timeout=30).read())

    def test_models_endpoint_lists_models(self):
        # Boost discovers backend models through /models, so this must work.
        model_ids = [m['id'] for m in self._get('/models')['data']]
        self.assertIn('DeepSeek-V4.1-Flash', model_ids)

    def test_chat_completion(self):
        body = json.dumps({
            'model': 'DeepSeek-V4.1-Flash',
            'messages': [{'role': 'user', 'content': 'Say hello in one word.'}],
            'max_tokens': 20,
        }).encode()
        req = urllib.request.Request(
            f'{ATLARA_BASE_URL}/chat/completions',
            data=body,
            headers={
                'Authorization': f'Bearer {ATLARA_API_KEY}',
                'Content-Type': 'application/json',
            },
        )
        resp = json.loads(urllib.request.urlopen(req, timeout=60).read())
        content = resp['choices'][0]['message']['content']
        self.assertTrue(len(content) > 0)

    def test_boost_auto_registers_atlara(self):
        env = os.environ.copy()
        env['HARBOR_ATLARA_API_KEY'] = ATLARA_API_KEY
        with patch.dict(os.environ, env, clear=True):
            if 'config' in sys.modules:
                del sys.modules['config']
            import config

            self.assertIn(ATLARA_BASE_URL, config.BOOST_APIS)


if __name__ == '__main__':
    unittest.main()
