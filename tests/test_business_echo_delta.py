"""G3 only: echo the original accepted binding, not model-supplied text."""
import unittest
from test_task_center_mcp_service import MCPTaskServiceTests as Fixture,KEY
from task_center_mcp_service import MCPTaskService

class BusinessEchoTests(unittest.TestCase):
    setUp=Fixture.setUp
    tearDown=Fixture.tearDown
    submit_value=Fixture.submit_value
    def test_original_id_echo_does_not_change_visibility(self):
        value=self.submit_value();accepted=self.service.submit(value)
        self.assertEqual(self.service.status(accepted['task_id'])['idempotency_key'],value['idempotency_key'])
        self.assertEqual(self.service.result(accepted['task_id'])['idempotency_key'],value['idempotency_key'])
        stranger=MCPTaskService(self.db,KEY,'tenant-mcp',self.master,'other-principal','project-mcp')
        with self.assertRaises(KeyError):stranger.result(accepted['task_id'])
        wrong_project=MCPTaskService(self.db,KEY,'tenant-mcp',self.master,'owner-1','other-project')
        with self.assertRaises(KeyError):wrong_project.status(accepted['task_id'])

if __name__=='__main__':unittest.main()
