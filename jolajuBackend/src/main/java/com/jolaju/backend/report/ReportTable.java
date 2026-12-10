package com.jolaju.backend.report;

import java.util.List;
import java.util.Map;

/** Relatório em formato tabular: o mesmo conteúdo serve JSON, CSV e PDF. */
public record ReportTable(String title, String subtitle, List<String> columns, List<List<String>> rows,
		Map<String, String> totals) {
}
