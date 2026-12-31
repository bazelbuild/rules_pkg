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

"""Analysis-computed RPM partitions, independent of language-specific policy."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load(
    "//pkg:mappings.bzl",
    "pkg_attributes",
    "pkg_files",
    "pkg_mkdirs",
    "pkg_mklink",
)
load(
    "//pkg:providers.bzl",
    "PackageDirsInfo",
    "PackageFilegroupInfo",
    "PackageFilesInfo",
    "PackageSymlinkInfo",
)
load("//pkg:rpm.bzl", "pkg_rpm", "pkg_sub_rpm")
load("//pkg:rpm_pfg.bzl", "PackageRPMContentsInfo", "PackageSubRPMInfo")

def _filegroup(
        ctx,
        file_path = None,
        file_mode = "0644",
        dir_path = None,
        dir_mode = "0755",
        link_dest = None,
        link_target = None):
    pkg_files_entries = []
    if file_path:
        pkg_files_entries.append((
            PackageFilesInfo(
                dest_src_map = {file_path: ctx.file.src},
                attributes = {
                    "mode": file_mode,
                    "user": "root",
                    "group": "root",
                },
            ),
            ctx.label,
        ))
    pkg_dirs_entries = []
    if dir_path:
        pkg_dirs_entries.append((
            PackageDirsInfo(
                dirs = [dir_path],
                attributes = {
                    "mode": dir_mode,
                    "user": "root",
                    "group": "root",
                },
            ),
            ctx.label,
        ))
    pkg_symlinks_entries = []
    if link_dest:
        pkg_symlinks_entries.append((
            PackageSymlinkInfo(
                destination = link_dest,
                target = link_target,
                attributes = {
                    "mode": "0777",
                    "user": "root",
                    "group": "root",
                },
            ),
            ctx.label,
        ))
    return PackageFilegroupInfo(
        pkg_files = pkg_files_entries,
        pkg_dirs = pkg_dirs_entries,
        pkg_symlinks = pkg_symlinks_entries,
    )

def _subrpm(name, contents = None, requires = None, provides = None):
    return PackageSubRPMInfo(
        package_name = name,
        summary = name,
        description = name,
        requires = requires or [],
        provides = provides or [],
        contents = contents,
    )

def _contents_impl(ctx):
    main = _filegroup(
        ctx,
        file_path = "/usr/share/contents/main",
        file_mode = "0644",
        dir_path = "/usr/share/contents",
        dir_mode = "0750",
        link_dest = "/usr/share/contents/main-link",
        link_target = "main",
    )
    lib = _filegroup(
        ctx,
        file_path = "/usr/share/contents/lib",
        file_mode = "0755",
        dir_path = "/usr/share/contents/lib.d",
        dir_mode = "0700",
        link_dest = "/usr/share/contents/lib-link",
        link_target = "lib",
    )
    return [
        PackageRPMContentsInfo(
            main = main,
            subrpms = [
                _subrpm(
                    "lib",
                    lib,
                    requires = ["lib-req"],
                    provides = ["lib-cap"],
                ),
                _subrpm("compat", _filegroup(ctx)),
            ],
            requires = ["from-plan", "shared"],
            provides = ["plan-capability"],
            debuginfo = ctx.attr.debuginfo,
        ),
        DefaultInfo(files = depset([ctx.file.src])),
    ]

_contents = rule(
    implementation = _contents_impl,
    attrs = {
        "src": attr.label(allow_single_file = True),
        "debuginfo": attr.bool(),
    },
)

def _extra_contents_impl(ctx):
    main = _filegroup(
        ctx,
        file_path = "/usr/share/extra/main",
        file_mode = "0640",
        dir_path = "/usr/share/extra",
        dir_mode = "0755",
        link_dest = "/usr/share/extra/main-link",
        link_target = "main",
    )
    extra_sub = _filegroup(
        ctx,
        file_path = "/usr/share/extra/sub",
        file_mode = "0644",
        dir_path = "/usr/share/extra/sub.d",
        dir_mode = "0750",
        link_dest = "/usr/share/extra/sub-link",
        link_target = "sub",
    )
    return [
        PackageRPMContentsInfo(
            main = main,
            subrpms = [
                _subrpm(
                    "extra",
                    extra_sub,
                    requires = ["extra-req"],
                    provides = ["extra-cap"],
                ),
            ],
            requires = ["from-extra", "shared"],
            provides = ["extra-capability", "plan-capability"],
            debuginfo = ctx.attr.debuginfo,
        ),
        DefaultInfo(files = depset([ctx.file.src])),
    ]

_extra_contents = rule(
    implementation = _extra_contents_impl,
    attrs = {
        "src": attr.label(allow_single_file = True),
        "debuginfo": attr.bool(),
    },
)

def _debuginfo_subrpm_contents_impl(ctx):
    return [
        PackageRPMContentsInfo(
            main = _filegroup(ctx, file_path = "/usr/share/debug-collision/main"),
            subrpms = [_subrpm("debuginfo", _filegroup(ctx))],
            requires = [],
            provides = [],
            debuginfo = ctx.attr.debuginfo,
        ),
        DefaultInfo(files = depset([ctx.file.src])),
    ]

_debuginfo_subrpm_contents = rule(
    implementation = _debuginfo_subrpm_contents_impl,
    attrs = {
        "src": attr.label(allow_single_file = True),
        "debuginfo": attr.bool(),
    },
)

def _minimal_contents_impl(_ctx):
    return [
        PackageRPMContentsInfo(debuginfo = None),
        DefaultInfo(files = depset()),
    ]

_minimal_contents = rule(
    implementation = _minimal_contents_impl,
)

def _empty_subrpm_name_contents_impl(ctx):
    return [
        PackageRPMContentsInfo(
            subrpms = [_subrpm("", _filegroup(ctx))],
        ),
        DefaultInfo(files = depset([ctx.file.src])),
    ]

_empty_subrpm_name_contents = rule(
    implementation = _empty_subrpm_name_contents_impl,
    attrs = {"src": attr.label(allow_single_file = True)},
)

def _dual_provider_contents_impl(ctx):
    fallback_fg = _filegroup(ctx, file_path = "/usr/share/dual/fallback")
    main_fg = _filegroup(ctx, file_path = "/usr/share/dual/main")
    return [
        fallback_fg,
        PackageRPMContentsInfo(main = main_fg),
        DefaultInfo(files = depset([ctx.file.src])),
    ]

_dual_provider_contents = rule(
    implementation = _dual_provider_contents_impl,
    attrs = {"src": attr.label(allow_single_file = True)},
)

def _minimal_subrpm_contents_impl(ctx):
    return [
        PackageRPMContentsInfo(
            main = _filegroup(ctx, file_path = "/usr/share/meta/main"),
            subrpms = [
                PackageSubRPMInfo(
                    package_name = "meta",
                    summary = "meta",
                    description = "meta",
                ),
            ],
        ),
    ]

_minimal_subrpm_contents = rule(
    implementation = _minimal_subrpm_contents_impl,
    attrs = {"src": attr.label(allow_single_file = True)},
)

def _implicit_inputs_contents_impl(ctx):
    return [
        PackageRPMContentsInfo(
            main = _filegroup(ctx, file_path = "/usr/share/implicit/main"),
            subrpms = [
                PackageSubRPMInfo(
                    package_name = "fromsrc",
                    summary = "fromsrc",
                    description = "fromsrc",
                    srcs = [ctx.attr.sub_src],
                ),
            ],
        ),
        DefaultInfo(files = depset()),
    ]

_implicit_inputs_contents = rule(
    implementation = _implicit_inputs_contents_impl,
    attrs = {
        "src": attr.label(allow_single_file = True),
        "sub_src": attr.label(mandatory = True),
    },
)

def _invalid_subrpm_name_contents_impl(ctx):
    if ctx.attr.omit_name:
        subrpm = PackageSubRPMInfo(summary = "missing")
    else:
        subrpm = PackageSubRPMInfo(package_name = ctx.attr.subpkg_name)
    return [
        PackageRPMContentsInfo(subrpms = [subrpm]),
    ]

_invalid_subrpm_name_contents = rule(
    implementation = _invalid_subrpm_name_contents_impl,
    attrs = {
        "omit_name": attr.bool(),
        "subpkg_name": attr.string(),
    },
)

def _action_content(actions, suffix):
    for action in actions:
        for output in action.outputs.to_list():
            if output.basename.endswith(suffix):
                return action.content
    fail("Missing action output ending with " + suffix)

def _contents_test_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    actions = analysistest.target_actions(env)
    rpm_action = [a for a in actions if a.mnemonic == "MakeRpm"][0]
    debuginfo_args = [
        arg
        for arg in rpm_action.argv
        if arg.startswith("--debuginfo_type=")
    ]
    package_name = ctx.attr.package_name
    expected = [package_name + "-1.0-1.noarch.rpm"]
    for subpkg in ctx.attr.expected_subrpms:
        expected.append(package_name + "-" + subpkg + "-1.0-1.noarch.rpm")
    if ctx.attr.debuginfo:
        asserts.equals(env, 1, len(debuginfo_args))
        if debuginfo_args[0] != "--debuginfo_type=none":
            expected.append(package_name + "-debuginfo-1.0-1.noarch.rpm")
    else:
        asserts.equals(env, [], debuginfo_args)
    asserts.equals(
        env,
        sorted(expected),
        sorted([f.basename for f in target[DefaultInfo].files.to_list()]),
    )
    preamble_lines = _action_content(actions, ".spec.preamble").splitlines()
    actual_requires = [
        line
        for line in preamble_lines
        if line.startswith("Requires: ")
    ]
    asserts.equals(
        env,
        ["Requires: " + req for req in ctx.attr.expected_requires],
        actual_requires,
    )
    actual_provides = [
        line
        for line in preamble_lines
        if line.startswith("Provides: ")
    ]
    asserts.equals(
        env,
        ["Provides: " + prov for prov in ctx.attr.expected_provides],
        actual_provides,
    )
    main_files = _action_content(actions, ".spec.files")
    for snippet in ctx.attr.expected_main_files:
        asserts.true(
            env,
            snippet in main_files,
            "Missing %r in .spec.files:\n%s" % (snippet, main_files),
        )
    for snippet in ctx.attr.forbidden_main_files:
        asserts.false(
            env,
            snippet in main_files,
            "Unexpected %r in .spec.files:\n%s" % (snippet, main_files),
        )
    if ctx.attr.expected_subrpm_snippets or ctx.attr.forbidden_subrpm_snippets:
        subrpms = _action_content(actions, ".spec.subrpms")
        for snippet in ctx.attr.expected_subrpm_snippets:
            asserts.true(
                env,
                snippet in subrpms,
                "Missing %r in .spec.subrpms:\n%s" % (snippet, subrpms),
            )
        for snippet in ctx.attr.forbidden_subrpm_snippets:
            asserts.false(
                env,
                snippet in subrpms,
                "Unexpected %r in .spec.subrpms:\n%s" % (snippet, subrpms),
            )
    install = _action_content(actions, ".spec.install")
    for snippet in ctx.attr.expected_install_snippets:
        asserts.true(
            env,
            snippet in install,
            "Missing %r in .spec.install:\n%s" % (snippet, install),
        )
    asserts.true(
        env,
        any([f.basename == "payload.txt" for f in rpm_action.inputs.to_list()]),
    )
    asserts.true(
        env,
        any([
            arg == "payload.txt" or arg.endswith("/payload.txt")
            for arg in rpm_action.argv
        ]),
    )
    return analysistest.end(env)

_contents_test = analysistest.make(
    _contents_test_impl,
    attrs = {
        "debuginfo": attr.bool(),
        "package_name": attr.string(),
        "expected_subrpms": attr.string_list(),
        "expected_requires": attr.string_list(),
        "expected_provides": attr.string_list(),
        "expected_main_files": attr.string_list(),
        "forbidden_main_files": attr.string_list(),
        "expected_subrpm_snippets": attr.string_list(),
        "forbidden_subrpm_snippets": attr.string_list(),
        "expected_install_snippets": attr.string_list(),
    },
)

def _failure_test_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.expect_failure(env, ctx.attr.expected_message)
    return analysistest.end(env)

_failure_test = analysistest.make(
    _failure_test_impl,
    expect_failure = True,
    attrs = {"expected_message": attr.string()},
)

def contents_tests(name, payload = Label("//tests/rpm_contents:payload.txt")):
    """Exercise provider-driven outputs, coexistence, and collision checks.

    Args:
        name: Prefix for the test suite and its fixtures.
        payload: Payload file label used by the analysis fixtures.
    """
    _contents(name = name + "_contents", src = payload, tags = ["manual"])
    _contents(
        name = name + "_debug_contents",
        src = payload,
        debuginfo = True,
        tags = ["manual"],
    )
    _extra_contents(
        name = name + "_extra_contents",
        src = payload,
        debuginfo = True,
        tags = ["manual"],
    )
    _debuginfo_subrpm_contents(
        name = name + "_debuginfo_subrpm_contents",
        src = payload,
        tags = ["manual"],
    )
    _minimal_contents(
        name = name + "_minimal_contents",
        tags = ["manual"],
    )
    _empty_subrpm_name_contents(
        name = name + "_empty_subrpm_name_contents",
        src = payload,
        tags = ["manual"],
    )
    _dual_provider_contents(
        name = name + "_dual_provider_contents",
        src = payload,
        tags = ["manual"],
    )
    _minimal_subrpm_contents(
        name = name + "_minimal_subrpm_contents",
        src = payload,
        tags = ["manual"],
    )
    _invalid_subrpm_name_contents(
        name = name + "_missing_subrpm_name_contents",
        omit_name = True,
        tags = ["manual"],
    )
    _invalid_subrpm_name_contents(
        name = name + "_whitespace_subrpm_name_contents",
        subpkg_name = "   ",
        tags = ["manual"],
    )
    _invalid_subrpm_name_contents(
        name = name + "_colon_subrpm_name_contents",
        subpkg_name = "bad:name",
        tags = ["manual"],
    )
    pkg_sub_rpm(
        name = name + "_legacy",
        package_name = "lib",
        srcs = [],
        tags = ["manual"],
    )
    pkg_sub_rpm(
        name = name + "_explicit_debuginfo_subrpm",
        package_name = "debuginfo",
        srcs = [],
        tags = ["manual"],
    )
    pkg_sub_rpm(
        name = name + "_subrpm_with_contents_src",
        package_name = "badsub",
        srcs = [":" + name + "_dual_provider_contents"],
        tags = ["manual"],
    )
    pkg_files(
        name = name + "_manual_main_files",
        srcs = [payload],
        prefix = "/usr/share/manual",
        attributes = pkg_attributes(mode = "0644", user = "root", group = "root"),
        tags = ["manual"],
    )
    pkg_mkdirs(
        name = name + "_manual_main_dirs",
        dirs = ["/usr/share/manual"],
        attributes = pkg_attributes(mode = "0755", user = "root", group = "root"),
        tags = ["manual"],
    )
    pkg_mklink(
        name = name + "_manual_main_link",
        link_name = "/usr/share/manual/link",
        target = "payload.txt",
        attributes = pkg_attributes(mode = "0777", user = "root", group = "root"),
        tags = ["manual"],
    )
    pkg_files(
        name = name + "_manual_sub_files",
        srcs = [payload],
        prefix = "/usr/share/manual-sub",
        attributes = pkg_attributes(mode = "0640", user = "root", group = "root"),
        tags = ["manual"],
    )
    _implicit_inputs_contents(
        name = name + "_implicit_inputs_contents",
        src = payload,
        sub_src = ":" + name + "_manual_sub_files",
        tags = ["manual"],
    )
    pkg_mkdirs(
        name = name + "_manual_sub_dirs",
        dirs = ["/usr/share/manual-sub"],
        attributes = pkg_attributes(mode = "0750", user = "root", group = "root"),
        tags = ["manual"],
    )
    pkg_mklink(
        name = name + "_manual_sub_link",
        link_name = "/usr/share/manual-sub/link",
        target = "payload.txt",
        attributes = pkg_attributes(mode = "0777", user = "root", group = "root"),
        tags = ["manual"],
    )
    pkg_sub_rpm(
        name = name + "_manual_subrpm",
        package_name = "manual",
        summary = "manual",
        description = "manual",
        requires = ["manual-req"],
        provides = ["manual-cap"],
        srcs = [
            ":" + name + "_manual_sub_files",
            ":" + name + "_manual_sub_dirs",
            ":" + name + "_manual_sub_link",
        ],
        tags = ["manual"],
    )

    base_main_files = [
        '%attr(0644, root, root)  "/usr/share/contents/main"',
        '%attr(0750, root, root) %dir "/usr/share/contents"',
        '%attr(0777, root, root)  "/usr/share/contents/main-link"',
    ]
    base_subrpm_snippets = [
        "%files compat",
        "%files lib",
        "Requires: lib-req",
        "Provides: lib-cap",
        '%attr(0755, root, root)  "/usr/share/contents/lib"',
        '%attr(0700, root, root) %dir "/usr/share/contents/lib.d"',
        '%attr(0777, root, root)  "/usr/share/contents/lib-link"',
    ]
    base_install_snippets = [
        "install -d '%{buildroot}//usr/share/contents'",
        "%{__ln_s} 'main' '%{buildroot}//usr/share/contents/main-link'",
        "install -d '%{buildroot}//usr/share/contents/lib.d'",
        "%{__ln_s} 'lib' '%{buildroot}//usr/share/contents/lib-link'",
    ]

    for suffix in ["positive", "auto_debug", "explicit_debug"]:
        pkg_rpm(
            name = name + "_" + suffix + "_rpm",
            package_name = "contents-" + suffix,
            srcs = [
                ":" + name + (
                    "_debug_contents" if suffix == "auto_debug" else "_contents"
                ),
            ],
            debuginfo = suffix == "explicit_debug",
            summary = "Contents test",
            description = "Contents test",
            license = "Apache 2.0",
            architecture = "noarch",
            version = "1.0",
            release = "1",
            requires = ["from-attr", "shared"],
            tags = ["manual"],
        )
        _contents_test(
            name = name + "_" + suffix,
            target_under_test = ":" + name + "_" + suffix + "_rpm",
            package_name = "contents-" + suffix,
            debuginfo = suffix != "positive",
            expected_subrpms = ["compat", "lib"],
            expected_requires = ["from-attr", "from-plan", "shared"],
            expected_provides = ["plan-capability"],
            expected_main_files = base_main_files,
            expected_subrpm_snippets = base_subrpm_snippets,
            expected_install_snippets = base_install_snippets,
        )

    pkg_rpm(
        name = name + "_coexist_rpm",
        package_name = "contents-coexist",
        srcs = [
            ":" + name + "_manual_main_files",
            ":" + name + "_manual_main_dirs",
            ":" + name + "_manual_main_link",
            ":" + name + "_contents",
        ],
        subrpms = [":" + name + "_manual_subrpm"],
        summary = "Contents coexist test",
        description = "Contents coexist test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        requires = ["from-attr", "shared"],
        provides = ["attr-capability"],
        tags = ["manual"],
    )
    _contents_test(
        name = name + "_coexist",
        target_under_test = ":" + name + "_coexist_rpm",
        package_name = "contents-coexist",
        debuginfo = False,
        expected_subrpms = ["compat", "lib", "manual"],
        expected_requires = ["from-attr", "from-plan", "shared"],
        expected_provides = ["attr-capability", "plan-capability"],
        expected_main_files = base_main_files + [
            '%attr(0644, root, root)  "/usr/share/manual/payload.txt"',
            '%attr(0755, root, root) %dir "/usr/share/manual"',
            '%attr(0777, root, root)  "/usr/share/manual/link"',
        ],
        expected_subrpm_snippets = base_subrpm_snippets + [
            "%files manual",
            "Requires: manual-req",
            "Provides: manual-cap",
            '%attr(0640, root, root)  "/usr/share/manual-sub/payload.txt"',
            '%attr(0750, root, root) %dir "/usr/share/manual-sub"',
            '%attr(0777, root, root)  "/usr/share/manual-sub/link"',
        ],
        expected_install_snippets = base_install_snippets + [
            "install -d '%{buildroot}//usr/share/manual'",
            "%{__ln_s} 'payload.txt' '%{buildroot}//usr/share/manual/link'",
            "install -d '%{buildroot}//usr/share/manual-sub'",
            "%{__ln_s} 'payload.txt' '%{buildroot}//usr/share/manual-sub/link'",
        ],
    )

    pkg_rpm(
        name = name + "_multi_rpm",
        package_name = "contents-multi",
        srcs = [
            ":" + name + "_contents",
            ":" + name + "_extra_contents",
        ],
        summary = "Contents multi-provider test",
        description = "Contents multi-provider test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        requires = ["from-attr", "shared"],
        provides = ["attr-capability"],
        tags = ["manual"],
    )
    _contents_test(
        name = name + "_multi",
        target_under_test = ":" + name + "_multi_rpm",
        package_name = "contents-multi",
        debuginfo = True,
        expected_subrpms = ["compat", "extra", "lib"],
        expected_requires = [
            "from-attr",
            "from-extra",
            "from-plan",
            "shared",
        ],
        expected_provides = [
            "attr-capability",
            "extra-capability",
            "plan-capability",
        ],
        expected_main_files = base_main_files + [
            '%attr(0640, root, root)  "/usr/share/extra/main"',
            '%attr(0755, root, root) %dir "/usr/share/extra"',
            '%attr(0777, root, root)  "/usr/share/extra/main-link"',
        ],
        expected_subrpm_snippets = base_subrpm_snippets + [
            "%files extra",
            "Requires: extra-req",
            "Provides: extra-cap",
            '%attr(0644, root, root)  "/usr/share/extra/sub"',
            '%attr(0750, root, root) %dir "/usr/share/extra/sub.d"',
            '%attr(0777, root, root)  "/usr/share/extra/sub-link"',
        ],
        expected_install_snippets = base_install_snippets + [
            "install -d '%{buildroot}//usr/share/extra'",
            "%{__ln_s} 'main' '%{buildroot}//usr/share/extra/main-link'",
            "install -d '%{buildroot}//usr/share/extra/sub.d'",
            "%{__ln_s} 'sub' '%{buildroot}//usr/share/extra/sub-link'",
        ],
    )

    pkg_rpm(
        name = name + "_duplicate_rpm",
        package_name = "contents-duplicate",
        srcs = [":" + name + "_contents"],
        subrpms = [":" + name + "_legacy"],
        summary = "Contents duplicate test",
        description = "Contents duplicate test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_duplicate",
        target_under_test = ":" + name + "_duplicate_rpm",
        expected_message = "Duplicate RPM subpackage: lib",
    )

    pkg_rpm(
        name = name + "_debuginfo_collision_explicit_rpm",
        package_name = "contents-debuginfo-explicit",
        srcs = [":" + name + "_debuginfo_subrpm_contents"],
        debuginfo = True,
        summary = "Contents debuginfo collision test",
        description = "Contents debuginfo collision test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_debuginfo_collision_explicit",
        target_under_test = ":" + name + "_debuginfo_collision_explicit_rpm",
        expected_message = (
            "RPM subpackage 'debuginfo' collides with generated debuginfo"
        ),
    )

    pkg_rpm(
        name = name + "_debuginfo_collision_computed_rpm",
        package_name = "contents-debuginfo-computed",
        srcs = [":" + name + "_debug_contents"],
        subrpms = [":" + name + "_explicit_debuginfo_subrpm"],
        summary = "Contents debuginfo collision test",
        description = "Contents debuginfo collision test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_debuginfo_collision_computed",
        target_under_test = ":" + name + "_debuginfo_collision_computed_rpm",
        expected_message = (
            "RPM subpackage 'debuginfo' collides with generated debuginfo"
        ),
    )

    pkg_rpm(
        name = name + "_minimal_rpm",
        package_name = "contents-minimal",
        srcs = [
            ":" + name + "_manual_main_files",
            ":" + name + "_minimal_contents",
        ],
        summary = "Minimal contents provider test",
        description = "Minimal contents provider test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        requires = ["z-req", "a-req", "z-req"],
        provides = ["z-cap", "a-cap", "z-cap"],
        tags = ["manual"],
    )
    _contents_test(
        name = name + "_minimal",
        target_under_test = ":" + name + "_minimal_rpm",
        package_name = "contents-minimal",
        debuginfo = False,
        expected_subrpms = [],
        expected_requires = ["a-req", "z-req"],
        expected_provides = ["a-cap", "z-cap"],
        expected_main_files = [
            '%attr(0644, root, root)  "/usr/share/manual/payload.txt"',
        ],
        expected_subrpm_snippets = [],
        expected_install_snippets = [],
    )

    pkg_rpm(
        name = name + "_legacy_order_rpm",
        package_name = "contents-legacy-order",
        srcs = [":" + name + "_manual_main_files"],
        summary = "Legacy preamble order test",
        description = "Legacy preamble order test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        requires = ["z-req", "a-req"],
        provides = ["z-cap", "a-cap"],
        tags = ["manual"],
    )
    _contents_test(
        name = name + "_legacy_order",
        target_under_test = ":" + name + "_legacy_order_rpm",
        package_name = "contents-legacy-order",
        debuginfo = False,
        expected_subrpms = [],
        expected_requires = ["z-req", "a-req"],
        expected_provides = ["z-cap", "a-cap"],
        expected_main_files = [
            '%attr(0644, root, root)  "/usr/share/manual/payload.txt"',
        ],
        expected_subrpm_snippets = [],
        expected_install_snippets = [],
    )

    pkg_rpm(
        name = name + "_empty_subrpm_name_rpm",
        package_name = "contents-empty-subrpm-name",
        srcs = [":" + name + "_empty_subrpm_name_contents"],
        summary = "Empty subpackage name test",
        description = "Empty subpackage name test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_empty_subrpm_name",
        target_under_test = ":" + name + "_empty_subrpm_name_rpm",
        expected_message = (
            "RPM subpackage must specify a non-empty package_name"
        ),
    )

    pkg_rpm(
        name = name + "_subrpm_contents_src_rpm",
        package_name = "contents-subrpm-src",
        srcs = [":" + name + "_manual_main_files"],
        subrpms = [":" + name + "_subrpm_with_contents_src"],
        summary = "Subrpm contents provider rejection test",
        description = "Subrpm contents provider rejection test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_subrpm_contents_src",
        target_under_test = ":" + name + "_subrpm_contents_src_rpm",
        expected_message = (
            "PackageRPMContentsInfo is not supported in subrpm srcs"
        ),
    )

    pkg_rpm(
        name = name + "_minimal_subrpm_rpm",
        package_name = "contents-minimal-subrpm",
        srcs = [":" + name + "_minimal_subrpm_contents"],
        summary = "Minimal subrpm provider test",
        description = "Minimal subrpm provider test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _contents_test(
        name = name + "_minimal_subrpm",
        target_under_test = ":" + name + "_minimal_subrpm_rpm",
        package_name = "contents-minimal-subrpm",
        debuginfo = False,
        expected_subrpms = ["meta"],
        expected_requires = [],
        expected_provides = [],
        expected_main_files = [
            '%attr(0644, root, root)  "/usr/share/meta/main"',
        ],
        expected_subrpm_snippets = [
            "%package meta",
            "%files meta",
            "%defattr(-,root,root)",
        ],
        expected_install_snippets = [],
    )

    pkg_rpm(
        name = name + "_implicit_inputs_rpm",
        package_name = "contents-implicit-inputs",
        srcs = [":" + name + "_implicit_inputs_contents"],
        summary = "Implicit payload inputs test",
        description = "Implicit payload inputs test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _contents_test(
        name = name + "_implicit_inputs",
        target_under_test = ":" + name + "_implicit_inputs_rpm",
        package_name = "contents-implicit-inputs",
        debuginfo = False,
        expected_subrpms = ["fromsrc"],
        expected_requires = [],
        expected_provides = [],
        expected_main_files = [
            '%attr(0644, root, root)  "/usr/share/implicit/main"',
        ],
        expected_subrpm_snippets = [
            "%files fromsrc",
            '%attr(0640, root, root)  "/usr/share/manual-sub/payload.txt"',
        ],
        expected_install_snippets = [],
    )

    pkg_rpm(
        name = name + "_dual_provider_main_rpm",
        package_name = "contents-dual-main",
        srcs = [":" + name + "_dual_provider_contents"],
        summary = "Dual provider precedence test",
        description = "Dual provider precedence test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _contents_test(
        name = name + "_dual_provider_main",
        target_under_test = ":" + name + "_dual_provider_main_rpm",
        package_name = "contents-dual-main",
        debuginfo = False,
        expected_subrpms = [],
        expected_requires = [],
        expected_provides = [],
        expected_main_files = [
            '%attr(0644, root, root)  "/usr/share/dual/main"',
        ],
        forbidden_main_files = [
            "/usr/share/dual/fallback",
        ],
        expected_subrpm_snippets = [],
        expected_install_snippets = [],
    )

    pkg_rpm(
        name = name + "_missing_subrpm_name_rpm",
        package_name = "contents-missing-subrpm-name",
        srcs = [":" + name + "_missing_subrpm_name_contents"],
        summary = "Missing subpackage name test",
        description = "Missing subpackage name test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_missing_subrpm_name",
        target_under_test = ":" + name + "_missing_subrpm_name_rpm",
        expected_message = (
            "RPM subpackage must specify a non-empty package_name"
        ),
    )

    pkg_rpm(
        name = name + "_whitespace_subrpm_name_rpm",
        package_name = "contents-whitespace-subrpm-name",
        srcs = [":" + name + "_whitespace_subrpm_name_contents"],
        summary = "Whitespace subpackage name test",
        description = "Whitespace subpackage name test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_whitespace_subrpm_name",
        target_under_test = ":" + name + "_whitespace_subrpm_name_rpm",
        expected_message = (
            "RPM subpackage must specify a non-empty package_name"
        ),
    )

    pkg_rpm(
        name = name + "_colon_subrpm_name_rpm",
        package_name = "contents-colon-subrpm-name",
        srcs = [":" + name + "_colon_subrpm_name_contents"],
        summary = "Colon subpackage name test",
        description = "Colon subpackage name test",
        license = "Apache 2.0",
        architecture = "noarch",
        version = "1.0",
        release = "1",
        tags = ["manual"],
    )
    _failure_test(
        name = name + "_colon_subrpm_name",
        target_under_test = ":" + name + "_colon_subrpm_name_rpm",
        expected_message = (
            "RPM subpackage name must not contain ':': bad:name"
        ),
    )

    native.test_suite(
        name = name,
        tests = [
            ":" + name + suffix
            for suffix in [
                "_positive",
                "_auto_debug",
                "_explicit_debug",
                "_coexist",
                "_multi",
                "_minimal",
                "_minimal_subrpm",
                "_implicit_inputs",
                "_dual_provider_main",
                "_legacy_order",
                "_duplicate",
                "_empty_subrpm_name",
                "_missing_subrpm_name",
                "_whitespace_subrpm_name",
                "_colon_subrpm_name",
                "_subrpm_contents_src",
                "_debuginfo_collision_explicit",
                "_debuginfo_collision_computed",
            ]
        ],
    )
