#!/usr/bin/env python3
"""`scripts/project-settings.py strip`: what it takes out of a project file, and what it leaves.

    python3 scripts/project-settings-test.py
"""
import importlib.util
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "project-settings.py"
spec = importlib.util.spec_from_file_location("project_settings", SCRIPT)
project_settings = importlib.util.module_from_spec(spec)
spec.loader.exec_module(project_settings)

KEPT = """\
				"LD_RUNPATH_SEARCH_PATHS[sdk=macosx*]" = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
"""
# What a template writes: a plain value, names with digits and lower case, a value holding ` = `
# and `;`, and a list.
WRITTEN = """\
				ENABLE_PREVIEWS = YES;
				GCC_WARN_64_TO_32_BIT_CONVERSION = YES;
				INFOPLIST_KEY_CFBundleDisplayName = "A = b; c";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
"""


def project(debug="", release=""):
    """A project file of one target, its two configurations holding the settings given."""
    return f"""\
// !$*UTF8*$!
{{
	objects = {{
/* Begin PBXNativeTarget section */
		0A /* Watch */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = 0D /* Build configuration list for PBXNativeTarget "Watch" */;
			name = Watch;
			SOMETHING = LEFT_ALONE;
		}};
/* End PBXNativeTarget section */
		0B /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{debug}			}};
			name = Debug;
		}};
		0C /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{release}			}};
			name = Release;
		}};
		0D /* Build configuration list for PBXNativeTarget "Watch" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				0B /* Debug */,
				0C /* Release */,
			);
			defaultConfigurationName = Release;
		}};
	}};
	rootObject = 0A /* Watch */;
}}
"""


class Strip(unittest.TestCase):
    def test_every_setting_goes_and_nothing_else_changes(self):
        text, removed = project_settings.strip(project(WRITTEN, "\t\t\t\tMTL_FAST_MATH = YES;\n"))
        self.assertEqual(text, project())
        self.assertEqual(removed, [
            "Watch, Debug: ENABLE_PREVIEWS = YES;",
            "Watch, Debug: GCC_WARN_64_TO_32_BIT_CONVERSION = YES;",
            'Watch, Debug: INFOPLIST_KEY_CFBundleDisplayName = "A = b; c";',
            'Watch, Debug: LD_RUNPATH_SEARCH_PATHS = ( "$(inherited)", "@executable_path/Frameworks", );',
            "Watch, Release: MTL_FAST_MATH = YES;",
        ])

    def test_the_kept_setting_stays_among_others(self):
        self.assertEqual(project_settings.strip(project(WRITTEN + KEPT))[0], project(KEPT))

    def test_the_repos_own_project_file_has_nothing_to_remove(self):
        text = project_settings.PROJECT.read_text()
        self.assertEqual(project_settings.strip(text), (text, []))

    def test_a_setting_it_cannot_read_is_an_error(self):
        with self.assertRaises(ValueError):
            project_settings.strip(project("\t\t\t\tODD = {\n\t\t\t\t\tA = B;\n\t\t\t\t};\n"))


class Command(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = Path(folder.name) / "project.pbxproj"

    def run_script(self, *arguments):
        return subprocess.run([sys.executable, "-I", str(SCRIPT), *arguments],
                              capture_output=True, text=True, timeout=10)

    def test_bare_it_prints_usage(self):
        result = self.run_script()
        self.assertEqual(result.returncode, 64)
        self.assertIn("project-settings.py strip", result.stderr)

    @unittest.skipUnless(shutil.which("plutil"), "plutil is macOS's")
    def test_it_writes_the_file(self):
        self.path.write_text(project(WRITTEN))
        result = self.run_script("strip", str(self.path))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.path.read_text(), project())
        self.assertIn("Removed 4.", result.stdout)

    @unittest.skipUnless(shutil.which("plutil"), "plutil is macOS's")
    def test_a_file_that_would_not_parse_is_left_alone(self):
        broken = project(WRITTEN).replace("rootObject = ", "rootObject ")
        self.path.write_text(broken)
        result = self.run_script("strip", str(self.path))
        self.assertEqual(result.returncode, 1)
        self.assertIn("Nothing was changed", result.stderr)
        self.assertEqual(self.path.read_text(), broken)


if __name__ == "__main__":
    unittest.main()
