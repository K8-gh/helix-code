Name:           helix
Version:        0.13.1
Release:        1%{?dist}
Summary:        Helix x86-64 programming language and GTK application
License:        MIT
URL:            https://github.com/K8-gh/helix-code
Source0:        helix-%{version}-payload.tar.gz
BuildArch:      x86_64
Requires:       gtk3
Requires:       shared-mime-info
Requires:       desktop-file-utils

%description
Helix is an experimental programming language for .hlx files, executed by its
x86-64 NASM runtime. This package includes the GTK application, runtime,
desktop menu entry, source-file MIME type, and language documentation.

%prep
%setup -q -c -T
tar -xzf %{SOURCE0}

%build
# The package contains prebuilt x86-64 NASM/GTK binaries.

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}
cp -a usr %{buildroot}/

%post
if [ -x /usr/bin/update-mime-database ]; then
    /usr/bin/update-mime-database /usr/share/mime >/dev/null 2>&1 || :
fi
if [ -x /usr/bin/update-desktop-database ]; then
    /usr/bin/update-desktop-database /usr/share/applications >/dev/null 2>&1 || :
fi
if [ -x /usr/bin/gtk-update-icon-cache ]; then
    /usr/bin/gtk-update-icon-cache -q -t /usr/share/icons/hicolor >/dev/null 2>&1 || :
fi

%postun
if [ "$1" -eq 0 ]; then
    if [ -x /usr/bin/update-mime-database ]; then
        /usr/bin/update-mime-database /usr/share/mime >/dev/null 2>&1 || :
    fi
    if [ -x /usr/bin/update-desktop-database ]; then
        /usr/bin/update-desktop-database /usr/share/applications >/dev/null 2>&1 || :
    fi
    if [ -x /usr/bin/gtk-update-icon-cache ]; then
        /usr/bin/gtk-update-icon-cache -q -t /usr/share/icons/hicolor >/dev/null 2>&1 || :
    fi
fi

%files
%{_bindir}/helix
%{_libexecdir}/helix/helix-linux-x86_64
%{_libexecdir}/helix/helix-terminal-linux
%{_datadir}/applications/helix.desktop
%{_datadir}/applications/mimeapps.list
%{_datadir}/mime/packages/k8-gh-helix.xml
%{_datadir}/icons/hicolor/512x512/apps/helix.png
%{_datadir}/icons/hicolor/512x512/mimetypes/k8-gh-helix-source.png
%doc %{_datadir}/doc/helix
%license %{_datadir}/licenses/helix/LICENSE
