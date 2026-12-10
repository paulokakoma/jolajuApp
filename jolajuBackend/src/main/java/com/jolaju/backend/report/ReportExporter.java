package com.jolaju.backend.report;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;

import com.lowagie.text.Document;
import com.lowagie.text.Element;
import com.lowagie.text.Font;
import com.lowagie.text.FontFactory;
import com.lowagie.text.PageSize;
import com.lowagie.text.Paragraph;
import com.lowagie.text.Phrase;
import com.lowagie.text.pdf.PdfPCell;
import com.lowagie.text.pdf.PdfPTable;
import com.lowagie.text.pdf.PdfWriter;
import org.springframework.stereotype.Component;

/** Converte um [ReportTable] em CSV (Excel em português) ou PDF (A4 horizontal). */
@Component
public class ReportExporter {

	public byte[] csv(ReportTable table) {
		StringBuilder out = new StringBuilder("﻿"); // BOM: acentos corretos no Excel
		out.append(cell(table.title())).append('\n');
		out.append(cell(table.subtitle())).append('\n').append('\n');
		out.append(line(table.columns()));
		for (List<String> row : table.rows()) {
			out.append(line(row));
		}
		out.append('\n');
		for (Map.Entry<String, String> total : table.totals().entrySet()) {
			out.append(cell(total.getKey())).append(';').append(cell(total.getValue())).append('\n');
		}
		return out.toString().getBytes(StandardCharsets.UTF_8);
	}

	public byte[] pdf(ReportTable table) {
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		Document document = new Document(PageSize.A4.rotate(), 28, 28, 28, 28);
		PdfWriter.getInstance(document, out);
		document.open();
		Font title = FontFactory.getFont(FontFactory.HELVETICA_BOLD, 16);
		Font small = FontFactory.getFont(FontFactory.HELVETICA, 9);
		Font header = FontFactory.getFont(FontFactory.HELVETICA_BOLD, 8, java.awt.Color.WHITE);
		Font body = FontFactory.getFont(FontFactory.HELVETICA, 8);

		document.add(new Paragraph("Jolaju — " + table.title(), title));
		document.add(new Paragraph(table.subtitle() + " · gerado a "
				+ ZonedDateTime.now(ZoneId.of("Africa/Luanda")).format(DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm")),
				small));
		document.add(new Paragraph(" "));

		PdfPTable grid = new PdfPTable(table.columns().size());
		grid.setWidthPercentage(100);
		grid.setHeaderRows(1);
		for (String column : table.columns()) {
			PdfPCell cell = new PdfPCell(new Phrase(column, header));
			cell.setBackgroundColor(new java.awt.Color(0x0B, 0x63, 0xE5));
			cell.setPadding(5);
			grid.addCell(cell);
		}
		boolean shade = false;
		for (List<String> row : table.rows()) {
			for (String value : row) {
				PdfPCell cell = new PdfPCell(new Phrase(value, body));
				cell.setPadding(4);
				if (shade) cell.setBackgroundColor(new java.awt.Color(0xF5, 0xF8, 0xFC));
				grid.addCell(cell);
			}
			shade = !shade;
		}
		if (table.rows().isEmpty()) {
			PdfPCell empty = new PdfPCell(new Phrase("Sem registos para os filtros escolhidos.", body));
			empty.setColspan(table.columns().size());
			empty.setPadding(8);
			empty.setHorizontalAlignment(Element.ALIGN_CENTER);
			grid.addCell(empty);
		}
		document.add(grid);

		document.add(new Paragraph(" "));
		PdfPTable totals = new PdfPTable(2);
		totals.setWidthPercentage(40);
		totals.setHorizontalAlignment(Element.ALIGN_RIGHT);
		for (Map.Entry<String, String> total : table.totals().entrySet()) {
			totals.addCell(new PdfPCell(new Phrase(total.getKey(), small)));
			PdfPCell value = new PdfPCell(new Phrase(total.getValue(), FontFactory.getFont(FontFactory.HELVETICA_BOLD, 9)));
			value.setHorizontalAlignment(Element.ALIGN_RIGHT);
			totals.addCell(value);
		}
		document.add(totals);
		document.close();
		return out.toByteArray();
	}

	private static String line(List<String> values) {
		StringBuilder line = new StringBuilder();
		for (int i = 0; i < values.size(); i++) {
			if (i > 0) line.append(';');
			line.append(cell(values.get(i)));
		}
		return line.append('\n').toString();
	}

	private static String cell(String value) {
		String v = value == null ? "" : value;
		return v.contains(";") || v.contains("\"") || v.contains("\n") ? '"' + v.replace("\"", "\"\"") + '"' : v;
	}
}
