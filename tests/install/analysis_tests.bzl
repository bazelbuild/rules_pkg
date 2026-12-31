# Copyright 2026 The Bazel Authors. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#    http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

"""Analysis tests for pkg_install."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")

def _installer_built_for_host_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    executable = target[DefaultInfo].files_to_run.executable

    installer_prefix = target.label.name + "_installer"
    installer_files = [
        f
        for f in target[DefaultInfo].default_runfiles.files.to_list()
        if f.basename.startswith(installer_prefix)
    ]
    asserts.true(
        env,
        len(installer_files) > 0,
        "no {} file found in the runfiles".format(installer_prefix),
    )
    for f in installer_files:
        asserts.false(
            env,
            f.root.path == executable.root.path,
            "{} is built for the target platform".format(f.short_path),
        )
    return analysistest.end(env)

installer_built_for_host_test = analysistest.make(
    _installer_built_for_host_test_impl,
    config_settings = {
        "//command_line_option:platforms": str(Label("//tests/install:no_python_platform")),
    },
)
