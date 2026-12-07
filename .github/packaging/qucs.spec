%global debug_package %{nil}
%global __brp_check_rpaths %{nil}

Name:           qucs
Version:        %{pkgver}
Release:        1%{?dist}
Summary:        Quite Universal Circuit Simulator
License:        GPL-2.0-or-later
URL:            https://github.com/Qucs/qucs

%description
Qucs is an integrated circuit simulator with a graphical schematic editor.
This package includes the qucsator simulation engine.

%install
cp -a %{stage}/. %{buildroot}/

%files -f %{filelist}
