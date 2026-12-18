# Copyright 2021 The Bazel Authors. All rights reserved.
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
"""Rules for creating install scripts from pkg_filegroups and friends.

This module provides an interface (`pkg_install`) for creating a `bazel
run`-able installation script.
"""

load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo")
load("@rules_pkg_providers//:providers.bzl", "PackageDirsInfo", "PackageFilegroupInfo", "PackageFilesInfo", "PackageSymlinkInfo")
load("@rules_python//python:defs.bzl", "py_binary")
load("//pkg/private:pkg_files.bzl", "create_mapping_context_from_ctx", "process_src", "write_manifest")

def _host_platform_transition_impl(settings, _attr):
    return {"//command_line_option:platforms": [str(settings["//command_line_option:host_platform"])]}

_host_platform_transition = transition(
    implementation = _host_platform_transition_impl,
    inputs = ["//command_line_option:host_platform"],
    outputs = ["//command_line_option:platforms"],
)

def _pkg_install_script_impl(ctx):
    script_file = ctx.outputs.out

    manifest_short_path = "/".join([p for p in [ctx.label.package, ctx.attr.name + "-install-manifest.json"] if p])
    if ctx.label.repo_name:
        manifest_short_path = "../{}/{}".format(ctx.label.repo_name, manifest_short_path)

    destdir = ctx.attr.destdir
    if ctx.attr.destdir_flag:
        if BuildSettingInfo in ctx.attr.destdir_flag:
            destdir = ctx.attr.destdir_flag[BuildSettingInfo].value

    # Get the label of the pkg_install target this script belongs to.
    #
    # This is super brittle, but I don't know how to otherwise get this
    # information without creating a circular dependency given the current state
    # of rules_python.

    # The name of the target is the name of this target, minus
    # "_install_script".
    label_str = str(ctx.label)[:-len("_install_script")]

    ctx.actions.expand_template(
        template = ctx.file._script_template,
        output = script_file,
        substitutions = {
            "{MANIFEST_INCLUSION}": manifest_short_path,
            # This is used to extend the manifest paths when the script is run
            # inside a build.
            "{WORKSPACE_NAME}": ctx.workspace_name,
            # Used to annotate --help with "bazel run //path/to/your:installer"
            "{TARGET_LABEL}": label_str,
            "{DEFAULT_DESTDIR}": destdir,
        },
        is_executable = True,
    )

    return [
        DefaultInfo(
            files = depset([script_file]),
            executable = script_file,
        ),
    ]

_pkg_install_script = rule(
    doc = """Create an executable package installation script.

    The outputs of this rule are a single python script intended to be used as
    an input to a `py_binary` target.
    """,
    implementation = _pkg_install_script_impl,
    attrs = {
        "out": attr.output(
            mandatory = True,
            doc = "Output path for the generated installer script. Must end in '.py'.",
        ),
        "destdir": attr.string(),
        "destdir_flag": attr.label(doc = "string flag to obtain destdir from"),
        # This is private for now -- one could perhaps imagine making this
        # public, but that would require more documentation of the underlying
        # scripts and expected interfaces.
        "_script_template": attr.label(
            allow_single_file = True,
            default = "//pkg/private:install.py.tpl",
        ),
    },
    executable = True,
)

def _pkg_install_impl(ctx):
    installer = ctx.executable.installer
    executable_name = ctx.label.name
    if installer.extension:
        executable_name += "." + installer.extension
    executable = ctx.actions.declare_file(executable_name)
    ctx.actions.symlink(output = executable, target_file = installer, is_executable = True)
    outputs = [executable]

    if installer.extension:
        installer_stem = installer.basename[:-len(installer.extension) - 1]
        for f in ctx.attr.installer[0][DefaultInfo].files.to_list():
            if f.dirname != installer.dirname:
                continue
            if f.basename == installer_stem:
                sibling_name = ctx.label.name
            elif f.basename == installer_stem + ".zip":
                sibling_name = ctx.label.name + ".zip"
            else:
                continue
            sibling = ctx.actions.declare_file(sibling_name)
            ctx.actions.symlink(output = sibling, target_file = f)
            outputs.append(sibling)

    mapping_context = create_mapping_context_from_ctx(ctx, label = ctx.label, default_mode = "0644")
    for src in ctx.attr.srcs:
        process_src(
            mapping_context,
            src = src,
            origin = src.label,
        )

    manifest_file = ctx.actions.declare_file(ctx.attr.name + "_install_script-install-manifest.json")

    # Write out the manifest in terms of "short" paths, which are those expected
    # when you make `bazel run`nable binaries).
    #
    # Note that these paths are different when used as tools run within a build.
    # See also
    # https://docs.bazel.build/versions/4.1.0/skylark/rules.html#tools-with-runfiles
    write_manifest(ctx, manifest_file, mapping_context.content_map, use_short_path = True)

    my_runfiles = ctx.runfiles(
        files = [manifest_file] + outputs,
        transitive_files = depset(
            direct = mapping_context.file_deps_direct,
            transitive = mapping_context.file_deps_transitive,
        ),
    ).merge(ctx.attr.installer[0][DefaultInfo].default_runfiles)

    return [
        DefaultInfo(
            files = depset(outputs),
            runfiles = my_runfiles,
            executable = executable,
        ),
    ]

_pkg_install = rule(
    doc = """Create an executable package installation script.

    The manifest and the files to install are built for the target platform,
    while the installer that copies them is built for the host platform, the
    one running `bazel run`.
    """,
    implementation = _pkg_install_impl,
    attrs = {
        "srcs": attr.label_list(
            mandatory = True,
            providers = [
                [PackageFilegroupInfo],
                [PackageFilesInfo],
                [PackageDirsInfo],
                [PackageSymlinkInfo],
            ],
            doc = "Source mapping/grouping targets",
        ),
        "installer": attr.label(
            cfg = _host_platform_transition,
            executable = True,
            mandatory = True,
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
    executable = True,
)

def pkg_install(name, srcs, destdir = None, destdir_flag = None, **kwargs):
    """Create an installer script from pkg_filegroups and friends.

    This macro allows users to create `bazel run`nable installation scripts
    using the pkg_filegroup framework.

    The files to install are built for the target platform, while the script
    that installs them is built for the host platform, so the files of a
    cross-compiled package can be installed locally.

    For example:

    ```python
    pkg_install(
        name = "install",
        srcs = [
            # mapping/grouping targets here
        ],
        destdir = "out/install",
    )
    ```

    Installation can be done by invoking:

    ```
    bazel run -- //path/to:install
    ```

    Additional features can be accessed by invoking the script with the --help
    option:

    ```
    bazel run -- //path/to:install --help
    ```

    WARNING: While this rule does function when being run from within a bazel
    rule, such use is not recommended.  If you do, **always** use the
    `--destdir` argument to specify the desired location for the installation to
    occur.  Not doing so can lead the outputs going to an unexpected location,
    or in some cases, failing.  Run the script command with `--help`, as
    mentioned above, for more details.

    One such use would be to run the script created by `pkg_install` to produce
    a directory output in the build root.  This may not function as expected or
    may suffer from poorly tested edge cases.  A purpose-written rule that would
    allow for creation of such directories is discussed in
    https://github.com/bazelbuild/rules_pkg/issues/388.

    Args:
        name: rule name
        srcs: pkg_filegroup framework mapping or grouping targets
        destdir: The default destination directory.

            If it is specified, this is the default destination to install
            the files. It is overridable by explicitly specifying `--destdir`
            in the command line or specifying the `DESTDIR` environment
            variable.

            If it is not specified, `--destdir` must be set on the command line,
            or the `DESTDIR` environment variable must be set.

            If this is an absolute path, it is used as-is. If this is a relative
            path, it is interpreted against `BUILD_WORKSPACE_DIRECTORY`.
        destdir_flag: A string_flag target used to obtain the value of destdir.
        **kwargs: common rule attributes

    """
    if destdir and destdir_flag:
        fail("You may only set on of destdir or destdir_flag")

    helper_kwargs = {
        "tags": (kwargs.get("tags") or []) + ["manual"],
        "testonly": kwargs.get("testonly"),
        "visibility": ["//visibility:private"],
    }

    _pkg_install_script(
        name = name + "_install_script",
        out = name + "_install_script.py",
        destdir = destdir,
        destdir_flag = destdir_flag,
        **helper_kwargs
    )

    py_binary(
        name = name + "_installer",
        srcs = [":" + name + "_install_script"],
        main = name + "_install_script.py",
        deps = [Label("//pkg/private:manifest"), Label("@rules_python//python/runfiles")],
        legacy_create_init = 0,
        srcs_version = "PY3",
        python_version = "PY3",
        **helper_kwargs
    )

    _pkg_install(
        name = name,
        srcs = srcs,
        installer = ":" + name + "_installer",
        **kwargs
    )
