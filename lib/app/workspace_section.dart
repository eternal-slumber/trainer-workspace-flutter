import 'package:flutter/material.dart';

enum WorkspaceSection {
  overview('Обзор', '/dashboard', Icons.home_outlined),
  calendar('Календарь', '/calendar', Icons.calendar_month_outlined),
  clients('Клиенты', '/trainees', Icons.person_outline),
  more('Ещё', '/more', Icons.more_horiz);

  const WorkspaceSection(this.title, this.route, this.icon);
  final String title, route;
  final IconData icon;
}
