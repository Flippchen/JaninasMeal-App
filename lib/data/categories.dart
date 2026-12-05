import 'package:flutter/material.dart';

import '../models/category.dart';

/// All recipe categories. The ids are stored inside recipes, so never change an
/// existing id - only titles and colors may be adjusted.
const kCategories = [
  Category(id: 'c2', title: 'Nudeln', color: Colors.deepOrange),
  Category(id: 'c5', title: 'Auflauf', color: Colors.lightBlue),
  Category(id: 'c12', title: 'Zucker & Jagdwurst', color: Color(0xffc09333)),
  Category(id: 'c1', title: 'Italienisch', color: Colors.deepPurple),
  Category(id: 'c7', title: 'Frühstück', color: Colors.amber),
  Category(id: 'c10', title: 'Salat', color: Colors.blueAccent),
  Category(id: 'c3', title: 'Backen - herzhaft', color: Colors.orange),
  Category(id: 'c4', title: 'Backen - süß', color: Colors.teal),
  Category(id: 'c6', title: 'Exotisch', color: Colors.green),
  Category(id: 'c8', title: 'Snacks', color: Colors.lightGreen),
  Category(id: 'c9', title: 'Gemeinsam Kochen', color: Colors.limeAccent),
  Category(id: 'c13', title: 'Süßes', color: Colors.pinkAccent),
];

Category? categoryById(String id) {
  for (final c in kCategories) {
    if (c.id == id) return c;
  }
  return null;
}
