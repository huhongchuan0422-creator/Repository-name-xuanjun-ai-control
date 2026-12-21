"""A community introduction keeps its paragraphs through the directory route."""
import unittest

import test_community_reports as fixtures


class CommunityDescriptionReadback(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        fixtures.CommunityReportJourney.setUpClass()

    def test_description_saved_and_read_back(self):
        journey = fixtures.CommunityReportJourney()
        journey.setUp()
        self.addCleanup(journey.tearDown)
        context = dict(workspace='other', web=journey.reviewer)
        draft = journey.call('register', {
            'name': 'Second test community',
            'description': 'First paragraph\r\nSecond paragraph',
            'contact': '',
        }, **context)
        self.assertEqual(draft['description'], 'First paragraph\nSecond paragraph')
        next_value = 'Updated introduction\nAnother paragraph'
        updated = journey.call('update', {
            'community_id': draft['id'], 'expected_version': draft['version'],
            'name': draft['name'], 'description': next_value, 'contact': '',
        }, **context)
        reopened = journey.call('status', {'community_id': draft['id']}, **context)
        self.assertEqual(reopened['description'], next_value)
        self.assertEqual(reopened['version'], updated['version'])
