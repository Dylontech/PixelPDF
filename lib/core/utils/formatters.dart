// Utilidades de formato para la interfaz (fechas, tamaños, nombres).

String formatearFecha(DateTime d) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(d.day)}/${dos(d.month)}/${d.year} ${dos(d.hour)}:${dos(d.minute)}';
}

String formatearTamano(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Nombre válido como archivo: cambia por `_` los caracteres que Android, iOS o
/// Windows no admiten.
String nombreDeArchivo(String nombre) =>
    nombre.replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1F]'), '_');

/// Minúsculas y sin acentos, para que buscar "nomina" encuentre "Nómina".
String normalizarBusqueda(String texto) {
  const con = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const sin = 'aaaaaeeeeiiiiooooouuuunc';
  return texto.toLowerCase().split('').map((c) {
    final i = con.indexOf(c);
    return i < 0 ? c : sin[i];
  }).join();
}

String nombreAutomatico(DateTime d) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return 'SCAN_${d.year}${dos(d.month)}${dos(d.day)}_${dos(d.hour)}${dos(d.minute)}';
}
