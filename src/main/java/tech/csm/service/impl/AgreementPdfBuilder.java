package tech.csm.service.impl;

import java.io.ByteArrayOutputStream;
import java.time.format.DateTimeFormatter;
import java.util.Locale;

import org.springframework.stereotype.Component;

import com.lowagie.text.Document;
import com.lowagie.text.DocumentException;
import com.lowagie.text.Element;
import com.lowagie.text.Font;
import com.lowagie.text.FontFactory;
import com.lowagie.text.PageSize;
import com.lowagie.text.Paragraph;
import com.lowagie.text.pdf.PdfWriter;

import tech.csm.entity.AgreementVersionEntity;
import tech.csm.exception.ProcedureException;

/**
 * Turns the stored text of an agreement version into a PDF (A4). The built-in Helvetica font has no rupee sign, so
 * it is written as "Rs."; characters outside Latin-1 are not supported in the PDF (the text itself is unaffected).
 */
@Component
public class AgreementPdfBuilder {

	private static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("dd MMM yyyy", Locale.ENGLISH);

	public byte[] build(AgreementVersionEntity v) {
		ByteArrayOutputStream out = new ByteArrayOutputStream();
		Document document = new Document(PageSize.A4, 54, 54, 54, 54);
		try {
			PdfWriter.getInstance(document, out);
			document.addTitle("Rent agreement " + v.unitCode() + " v" + v.versionNo());
			document.addCreator("House rental management");
			document.open();

			Font heading = FontFactory.getFont(FontFactory.HELVETICA_BOLD, 16);
			Font sub = FontFactory.getFont(FontFactory.HELVETICA, 10, java.awt.Color.DARK_GRAY);
			Font text = FontFactory.getFont(FontFactory.HELVETICA, 11);
			Font bold = FontFactory.getFont(FontFactory.HELVETICA_BOLD, 11);

			Paragraph title = new Paragraph("RENT AGREEMENT", heading);
			title.setAlignment(Element.ALIGN_CENTER);
			title.setSpacingAfter(4);
			document.add(title);
			Paragraph meta = new Paragraph(
					clean("Unit " + v.unitName() + " | Tenant " + v.tenantName() + " | Version " + v.versionNo()
							+ " | Made on " + v.createdAt().toLocalDate().format(DATE)),
					sub);
			meta.setAlignment(Element.ALIGN_CENTER);
			meta.setSpacingAfter(18);
			document.add(meta);

			for (String line : clean(v.body()).split("\\R", -1)) {
				Paragraph p = new Paragraph(line.isBlank() ? " " : line, text);
				p.setLeading(15);
				p.setSpacingAfter(4);
				document.add(p);
			}

			Paragraph accepted = new Paragraph(
					v.acceptedAt() == null ? "Not yet accepted by the tenant."
							: clean("Accepted by " + v.tenantName() + " (tenant) on " + v.acceptedAt().format(DATE)
									+ " at " + v.acceptedAt().toLocalTime().withNano(0) + "."),
					v.acceptedAt() == null ? text : bold);
			accepted.setSpacingBefore(24);
			document.add(accepted);
		} catch (DocumentException ex) {
			throw new ProcedureException("Could not make the PDF", ex);
		} finally {
			if (document.isOpen()) {
				document.close();
			}
		}
		return out.toByteArray();
	}

	/** Keeps the PDF readable with its built-in font. */
	private static String clean(String value) {
		return value == null ? "" : value.replace("₹", "Rs. ").replace("\t", "    ");
	}
}
