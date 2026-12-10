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
"""Rule for creating Debian packages."""

load("@rules_pkg_providers//:providers.bzl", "PackageVariablesInfo")
load("//pkg/private:util.bzl", "setup_output_files", "substitute_package_variables")

_tar_filetype = [".tar", ".tar.gz", ".tgz", ".tar.bz2", "tar.xz", "tar.zst"]

def _pkg_deb_impl(ctx):
    """The implementation for the pkg_deb rule."""

    package_file_name = ctx.attr.package_file_name
    if not package_file_name:
        package_file_name = "%s_%s_%s.deb" % (
            ctx.attr.package,
            ctx.attr.version,
            ctx.attr.architecture,
        )

    out_file = ctx.outputs.out or ctx.actions.declare_file(ctx.attr.name + ".deb")

    outputs, output_file, output_name = setup_output_files(
        ctx,
        package_file_name = package_file_name,
        default_output_file = out_file,
    )

    out_file_name_base = output_name.rsplit(".", 1)[0]
    changes_file = ctx.actions.declare_file(out_file_name_base + ".changes")
    outputs.append(changes_file)

    package = substitute_package_variables(ctx, ctx.attr.package)

    files = [ctx.file.data]
    args = ctx.actions.args()
    args.add("--output", output_file)
    args.add("--changes", changes_file)
    args.add("--data", ctx.file.data)
    args.add("--package", package)
    args.add("--maintainer", substitute_package_variables(ctx, ctx.attr.maintainer))

    if ctx.attr.architecture_file:
        if ctx.attr.architecture != "all":
            fail("Both architecture and architecture_file attributes were specified")
        args.add("--architecture", "@" + ctx.file.architecture_file.path)
        files.append(ctx.file.architecture_file)
    else:
        args.add("--architecture", substitute_package_variables(ctx, ctx.attr.architecture))

    if ctx.attr.preinst:
        args.add("--preinst", "@" + ctx.file.preinst.path)
        files.append(ctx.file.preinst)
    if ctx.attr.postinst:
        args.add("--postinst", "@" + ctx.file.postinst.path)
        files.append(ctx.file.postinst)
    if ctx.attr.prerm:
        args.add("--prerm", "@" + ctx.file.prerm.path)
        files.append(ctx.file.prerm)
    if ctx.attr.postrm:
        args.add("--postrm", "@" + ctx.file.postrm.path)
        files.append(ctx.file.postrm)
    if ctx.attr.config:
        args.add("--config", "@" + ctx.file.config.path)
        files.append(ctx.file.config)
    if ctx.attr.templates:
        args.add("--templates", "@" + ctx.file.templates.path)
        files.append(ctx.file.templates)
    if ctx.attr.triggers:
        args.add("--triggers", "@" + ctx.file.triggers.path)
        files.append(ctx.file.triggers)
    if ctx.attr.md5sums:
        args.add("--md5sums", "@" + ctx.file.md5sums.path)
        files.append(ctx.file.md5sums)

    # Conffiles can be specified by a file or a string list
    if ctx.attr.conffiles_file:
        if ctx.attr.conffiles:
            fail("Both conffiles and conffiles_file attributes were specified")
        args.add("--conffile", "@" + ctx.file.conffiles_file.path)
        files.append(ctx.file.conffiles_file)
    elif ctx.attr.conffiles:
        for cf in ctx.attr.conffiles:
            args.add("--conffile", cf)

    # Version and description can be specified by a file or inlined
    if ctx.attr.version_file:
        if ctx.attr.version:
            fail("Both version and version_file attributes were specified")
        args.add("--version", "@" + ctx.file.version_file.path)
        files.append(ctx.file.version_file)
    elif ctx.attr.version:
        args.add("--version", substitute_package_variables(ctx, ctx.attr.version))
    else:
        fail("Neither version_file nor version attribute was specified")

    if ctx.attr.description_file:
        if ctx.attr.description:
            fail("Both description and description_file attributes were specified")
        args.add("--description", "@" + ctx.file.description_file.path)
        files.append(ctx.file.description_file)
    elif ctx.attr.description:
        desc_file = ctx.actions.declare_file(out_file_name_base + ".description")
        ctx.actions.write(desc_file, substitute_package_variables(ctx, ctx.attr.description))
        files.append(desc_file)
        args.add("--description", "@" + desc_file.path)
    else:
        fail("Neither description_file nor description attribute was specified")

    if ctx.attr.changelog:
        args.add("--changelog", "@" + ctx.file.changelog.path)
        files.append(ctx.file.changelog)

    # Built using can also be specified by a file or inlined (but is not mandatory)
    if ctx.attr.built_using_file:
        if ctx.attr.built_using:
            fail("Both build_using and built_using_file attributes were specified")
        args.add("--built_using", "@" + ctx.file.built_using_file.path)
        files.append(ctx.file.built_using_file)
    elif ctx.attr.built_using:
        args.add("--built_using", substitute_package_variables(ctx, ctx.attr.built_using))

    if ctx.attr.depends_file:
        if ctx.attr.depends:
            fail("Both depends and depends_file attributes were specified")
        args.add("--depends", "@" + ctx.file.depends_file.path)
        files.append(ctx.file.depends_file)
    elif ctx.attr.depends:
        for d in ctx.attr.depends:
            args.add("--depends", substitute_package_variables(ctx, d))

    if ctx.attr.installed_size_file:
        if ctx.attr.installed_size:
            fail("Both installed_size and installed_size_file attributes were specified")
        args.add("--installed_size", "@" + ctx.file.installed_size_file.path)
        files.append(ctx.file.installed_size_file)
    elif ctx.attr.installed_size:
        args.add("--installed_size", substitute_package_variables(ctx, ctx.attr.installed_size))
    if ctx.attr.priority:
        args.add("--priority", substitute_package_variables(ctx, ctx.attr.priority))
    if ctx.attr.section:
        args.add("--section", substitute_package_variables(ctx, ctx.attr.section))
    if ctx.attr.homepage:
        args.add("--homepage", substitute_package_variables(ctx, ctx.attr.homepage))
    if ctx.attr.license:
        args.add("--license", substitute_package_variables(ctx, ctx.attr.license))
    if ctx.attr.vendor:
        args.add("--vendor", substitute_package_variables(ctx, ctx.attr.vendor))
    args.add("--control_compression", ctx.attr.control_compression)

    args.add("--distribution", substitute_package_variables(ctx, ctx.attr.distribution))
    args.add("--urgency", substitute_package_variables(ctx, ctx.attr.urgency))
    for d in ctx.attr.suggests:
        args.add("--suggests", substitute_package_variables(ctx, d))
    for d in ctx.attr.enhances:
        args.add("--enhances", substitute_package_variables(ctx, d))
    for d in ctx.attr.conflicts:
        args.add("--conflicts", substitute_package_variables(ctx, d))
    for d in ctx.attr.breaks:
        args.add("--breaks", substitute_package_variables(ctx, d))
    for d in ctx.attr.predepends:
        args.add("--pre_depends", substitute_package_variables(ctx, d))
    for d in ctx.attr.recommends:
        args.add("--recommends", substitute_package_variables(ctx, d))
    if ctx.attr.replaces_file:
        if ctx.attr.replaces:
            fail("Both replaces and replaces_file attributes were specified")
        args.add("--replaces", "@" + ctx.file.replaces_file.path)
        files.append(ctx.file.replaces_file)
    elif ctx.attr.replaces:
        for d in ctx.attr.replaces:
            args.add("--replaces", substitute_package_variables(ctx, d))

    if ctx.attr.provides_file:
        if ctx.attr.provides:
            fail("Both provides and provides_file attributes were specified")
        args.add("--provides", "@" + ctx.file.provides_file.path)
        files.append(ctx.file.provides_file)
    elif ctx.attr.provides:
        for d in ctx.attr.provides:
            args.add("--provides", substitute_package_variables(ctx, d))

    if ctx.attr.extra_control_file:
        args.add("--extra_control_file", ctx.file.extra_control_file.path)
        files.append(ctx.file.extra_control_file)

    args.set_param_file_format("flag_per_line")
    args.use_param_file("@%s", use_always = True)
    ctx.actions.run(
        mnemonic = "MakeDeb",
        executable = ctx.executable._make_deb,
        arguments = [args],
        inputs = files,
        outputs = [output_file, changes_file],
        env = {
            "LANG": "en_US.UTF-8",
            "LC_CTYPE": "UTF-8",
            "PYTHONIOENCODING": "UTF-8",
            "PYTHONUTF8": "1",
        },
    )
    output_groups = {
        "out": [out_file],
        "deb": [output_file],
        "changes": [changes_file],
    }
    return [
        OutputGroupInfo(**output_groups),
        DefaultInfo(
            files = depset([output_file]),
            runfiles = ctx.runfiles(files = outputs),
        ),
    ]

# A rule for creating a deb file, see README.md
pkg_deb = rule(
    implementation = _pkg_deb_impl,
    doc = """
    Create a Debian package.

    This rule produces 2 artifacts: a .deb and a .changes file. The DefaultInfo will
    include both. If you need downstream rule to specifically depend on only the .deb or
    .changes file then you can use `filegroup` to select distinct output groups.

    **OutputGroupInfo**
    - `out` the Debian package or a symlink to the actual package.
    - `deb` the package with any precise file name created with `package_file_name`.
    - `changes` the .changes file.
    """,
    attrs = {
        # @unsorted-dict-items
        "data": attr.label(
            doc = """A tar file that contains the data for the debian package.""",
            mandatory = True,
            allow_single_file = _tar_filetype,
        ),
        "control_compression": attr.string(
            doc = """The compression of the control archive, `gzip` (`control.tar.gz`) or `xz` (`control.tar.xz`).""",
            default = "gzip",
            values = ["gzip", "xz"],
        ),
        "package": attr.string(
            doc = "The name of the package",
            mandatory = True,
        ),
        "architecture": attr.string(
            default = "all",
            doc = """Package architecture. Must not be used with architecture_file.""",
        ),
        "architecture_file": attr.label(
            doc = """File that contains the package architecture.
            Must not be used with architecture.""",
            allow_single_file = True,
        ),
        "maintainer": attr.string(
            doc = "The maintainer of the package.",
            mandatory = True,
        ),
        "version": attr.string(
            doc = """Package version. Must not be used with `version_file`.""",
        ),
        "version_file": attr.label(
            doc = """File that contains the package version.
            Must not be used with `version`.""",
            allow_single_file = True,
        ),
        "config": attr.label(
            doc = """config file used for debconf integration.
            See https://www.debian.org/doc/debian-policy/ch-binary.html#prompting-in-maintainer-scripts.""",
            allow_single_file = True,
        ),
        "changelog": attr.label(
            doc = """The package changelog.
            See https://www.debian.org/doc/debian-policy/ch-source.html#s-dpkgchangelog.""",
            allow_single_file = True,
        ),
        "description": attr.string(
            doc = """The package description. Must not be used with `description_file`.""",
        ),
        "description_file": attr.label(
            doc = """The package description. Must not be used with `description`.""",
            allow_single_file = True,
        ),
        "distribution": attr.string(
            doc = """"distribution: See http://www.debian.org/doc/debian-policy.""",
            default = "unstable",
        ),
        "urgency": attr.string(
            doc = """"urgency: See http://www.debian.org/doc/debian-policy.""",
            default = "medium",
        ),
        "preinst": attr.label(
            doc = """"The pre-install script for the package.
            See http://www.debian.org/doc/debian-policy/ch-maintainerscripts.html.""",
            allow_single_file = True,
        ),
        "postinst": attr.label(
            doc = """The post-install script for the package.
            See http://www.debian.org/doc/debian-policy/ch-maintainerscripts.html.""",
            allow_single_file = True,
        ),
        "prerm": attr.label(
            doc = """The pre-remove script for the package.
            See http://www.debian.org/doc/debian-policy/ch-maintainerscripts.html.""",
            allow_single_file = True,
        ),
        "postrm": attr.label(
            doc = """The post-remove script for the package.
            See http://www.debian.org/doc/debian-policy/ch-maintainerscripts.html.""",
            allow_single_file = True,
        ),
        "templates": attr.label(
            doc = """templates file used for debconf integration.
            See https://www.debian.org/doc/debian-policy/ch-binary.html#prompting-in-maintainer-scripts.""",
            allow_single_file = True,
        ),
        "triggers": attr.label(
            doc = """triggers file for configuring installation events exchanged by packages.
            See https://wiki.debian.org/DpkgTriggers.""",
            allow_single_file = True,
        ),
        "md5sums": attr.label(
            doc = """A file listing md5 checksums of files in the data archive.
            This file is optional.
            See https://manpages.debian.org/bookworm/dpkg-dev/deb-md5sums.5.en.html.
            """,
            allow_single_file = True,
        ),
        "built_using": attr.string(
            doc = """The tool that were used to build this package provided either inline (with built_using) or from a file (with built_using_file).""",
        ),
        "built_using_file": attr.label(
            doc = """The tool that were used to build this package provided either inline (with built_using) or from a file (with built_using_file).""",
            allow_single_file = True,
        ),
        "conffiles": attr.string_list(
            doc = """The list of conffiles or a file containing one conffile per line. Each item is an absolute path on the target system where the deb is installed.
See https://www.debian.org/doc/debian-policy/ch-files.html#s-config-files.""",
            default = [],
        ),
        "conffiles_file": attr.label(
            doc = """The list of conffiles or a file containing one conffile per line. Each item is an absolute path on the target system where the deb is installed.
See https://www.debian.org/doc/debian-policy/ch-files.html#s-config-files.""",
            allow_single_file = True,
        ),
        "priority": attr.string(
            doc = """The priority of the package.
            See http://www.debian.org/doc/debian-policy/ch-archive.html#s-priorities.""",
        ),
        "section": attr.string(
            doc = """The section of the package.
            See http://www.debian.org/doc/debian-policy/ch-archive.html#s-subsections.""",
        ),
        "homepage": attr.string(doc = """The homepage of the project."""),
        "installed_size": attr.string(
            doc = """The approximate total size (in KiB) of the package's installed files.
            Corresponds to the Installed-Size field in the control file.
            See https://www.debian.org/doc/debian-policy/ch-controlfields.html#installed-size.
            Mutually exclusive with `installed_size_file`.""",
        ),
        "installed_size_file": attr.label(
            doc = """File that contains the approximate total size (in KiB) of the
            package's installed files. Mutually exclusive with `installed_size`.""",
            allow_single_file = True,
        ),
        "license": attr.string(doc = """The license of the project."""),
        "vendor": attr.string(doc = """The vendor of the package."""),
        "breaks": attr.string_list(
            doc = """See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            default = [],
        ),
        "conflicts": attr.string_list(
            doc = """See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            default = [],
        ),
        "depends": attr.string_list(
            doc = """See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            default = [],
        ),
        "depends_file": attr.label(
            doc = """File that contains a list of package dependencies. Must not be used with `depends`.
            See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            allow_single_file = True,
        ),
        "enhances": attr.string_list(
            doc = """See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            default = [],
        ),
        "provides": attr.string_list(
            doc = """See https://www.debian.org/doc/debian-policy/ch-relationships.html#virtual-packages-provides.""",
            default = [],
        ),
        "provides_file": attr.label(
            doc = """File that contains a list of provided packages. Must not be used with `provides`.
            See https://www.debian.org/doc/debian-policy/ch-relationships.html#virtual-packages-provides.""",
            allow_single_file = True,
        ),
        "predepends": attr.string_list(
            doc = """See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            default = [],
        ),
        "recommends": attr.string_list(
            doc = """See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            default = [],
        ),
        "replaces": attr.string_list(
            doc = """See https://www.debian.org/doc/debian-policy/ch-relationships.html#overwriting-files-and-replacing-packages-replaces.""",
            default = [],
        ),
        "replaces_file": attr.label(
            doc = """File that contains a list of replaced packages. Must not be used with `replaces`.
            See https://www.debian.org/doc/debian-policy/ch-relationships.html#overwriting-files-and-replacing-packages-replaces.""",
            allow_single_file = True,
        ),
        "suggests": attr.string_list(
            doc = """See http://www.debian.org/doc/debian-policy/ch-relationships.html#s-binarydeps.""",
            default = [],
        ),
        "extra_control_file": attr.label(
            doc = """File with extra control fields appended verbatim to the control file.
            This text is unparsed, so responsibility for correct syntax is up to the user.""",
            allow_single_file = True,
        ),

        # Common attributes
        "out": attr.output(
            doc = """See [Common Attributes](#out)""",
        ),
        "package_file_name": attr.string(
            doc = """See [Common Attributes](#package_file_name).
            Default: "{package}-{version}-{architecture}.deb""",
        ),
        "package_variables": attr.label(
            doc = """See [Common Attributes](#package_variables)""",
            providers = [PackageVariablesInfo],
        ),

        # Implicit dependencies.
        "_make_deb": attr.label(
            default = Label("//pkg/private/deb:make_deb"),
            cfg = "exec",
            executable = True,
            allow_files = True,
        ),
    },
)
