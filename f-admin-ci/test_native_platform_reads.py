"""Run the framed Unix RPC tests against the actual surgical graft."""

from pathlib import Path
import sys
from unittest.mock import patch

from integrate_native_platform_reads import assemble
import test_platform_read_bridge as baseline


class NativePlatformReads(baseline.PlatformReadBridge):
    def setUp(self):
        super().setUp()
        path = Path(__file__).with_name('community_mall_settings_bridge.py')
        public = path.read_text(encoding='utf-8')
        bridge = {}
        exec(compile(assemble(public, public), str(path), 'exec'), bridge)
        bindings = patch.multiple(
            sys.modules[baseline.__name__],
            send_mall_settings=bridge['send_mall_settings'],
            serve_mall_settings=bridge['serve_mall_settings'],
        )
        bindings.start()
        self.addCleanup(bindings.stop)
