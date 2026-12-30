#!/usr/bin/env python3
"""Selbstcheck: Fortschreibung von api/changelog_history.json in deploy.py."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import deploy  # noqa: E402


class ChangelogHistoryTest(unittest.TestCase):
    def test_seeds_from_old_version_data_when_history_missing(self):
        old_data = {
            'version': '0.15.4',
            'versionCode': 100048,
            'changelog': ['Alt A', '  Alt B  '],
        }
        result = deploy.merge_changelog_history(
            None,
            '0.15.5',
            100049,
            ['Neu A'],
            old_version_data=old_data,
            released_at='2026-12-30T22:15:00Z',
        )
        self.assertEqual(
            result,
            {
                'entries': [
                    {
                        'version': '0.15.5',
                        'versionCode': 100049,
                        'releasedAt': '2026-12-30T22:15:00Z',
                        'changelog': ['Neu A'],
                    },
                    {
                        'version': '0.15.4',
                        'versionCode': 100048,
                        'releasedAt': None,
                        'changelog': ['Alt A', 'Alt B'],
                    },
                ],
            },
        )

    def test_upserts_same_version_code_and_caps_max_entries(self):
        existing = {
            'entries': [
                {
                    'version': '0.1.0',
                    'versionCode': 1,
                    'releasedAt': '2026-01-01T00:00:00Z',
                    'changelog': ['First'],
                },
                {
                    'version': '0.1.1',
                    'versionCode': 2,
                    'releasedAt': '2026-01-02T00:00:00Z',
                    'changelog': ['Old text'],
                },
            ],
        }
        result = deploy.merge_changelog_history(
            existing,
            '0.1.1',
            2,
            ['Updated text'],
            released_at='2026-01-03T00:00:00Z',
            max_entries=2,
        )
        self.assertEqual(len(result['entries']), 2)
        self.assertEqual(result['entries'][0]['versionCode'], 2)
        self.assertEqual(result['entries'][0]['changelog'], ['Updated text'])
        self.assertEqual(result['entries'][1]['versionCode'], 1)

        capped = deploy.merge_changelog_history(
            result,
            '0.1.2',
            3,
            ['Third'],
            released_at='2026-01-04T00:00:00Z',
            max_entries=2,
        )
        self.assertEqual([e['versionCode'] for e in capped['entries']], [3, 2])

    def test_ignores_empty_new_changelog(self):
        existing = {
            'entries': [
                {
                    'version': '0.15.4',
                    'versionCode': 100048,
                    'releasedAt': '2026-12-20T00:00:00Z',
                    'changelog': ['Existing'],
                },
            ],
        }
        result = deploy.merge_changelog_history(
            existing,
            '0.15.5',
            100049,
            ['  ', ''],
        )
        self.assertEqual([e['versionCode'] for e in result['entries']], [100048])


if __name__ == '__main__':
    unittest.main()
