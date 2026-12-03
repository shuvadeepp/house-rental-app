package tech.csm.repository;

import java.sql.Types;
import java.time.LocalDate;
import java.util.List;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.PaymentEntity;
import tech.csm.util.Db;

/** Calls the USP_PAYMENT_* stored procedures. */
@Repository
public class PaymentRepository {

	private static final RowMapper<PaymentEntity> PAYMENT = (rs, i) -> new PaymentEntity(
			Db.integer(rs, "int_payment_id"), Db.integer(rs, "int_bill_id"), rs.getString("vch_bill_no"),
			Db.integer(rs, "int_application_id"), rs.getString("vch_application_no"),
			Db.integer(rs, "int_tenancy_id"), rs.getString("vch_unit_code"), rs.getString("vch_tenant_name"),
			Db.integer(rs, "int_payment_purpose_id"), rs.getString("vch_purpose_code"),
			rs.getString("vch_purpose_name"), Db.integer(rs, "int_payment_method_id"),
			rs.getString("vch_method_code"), rs.getString("vch_method_name"), Db.decimal(rs, "dec_amount"),
			Db.dateTime(rs, "dtm_paid_at"), rs.getString("vch_gateway"), rs.getString("vch_gateway_payment_id"),
			rs.getString("vch_reference_no"), Db.integer(rs, "int_status_id"), rs.getString("vch_status_code"),
			rs.getString("vch_status_name"), Db.integer(rs, "int_recorded_by"),
			rs.getString("vch_recorded_by_name"), Db.dateTime(rs, "dtm_created_at"));

	private final ProcedureExecutor executor;

	public PaymentRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public List<PaymentEntity> findByApplication(int applicationId) {
		return executor.execute(ProcCall.of("USP_PAYMENT_GET_BY_APPLICATION")
				.in("p_application_id", Types.INTEGER, applicationId).rows(PAYMENT)).rows();
	}

	/** Owner/admin pass userId = null; a tenant passes their own id and only sees their own payments. */
	public PagedRows<PaymentEntity> findAll(int page, int size, String search, Integer statusId, Integer purposeId,
			Integer billId, Integer userId, LocalDate from, LocalDate to) {
		ProcResult result = executor.execute(ProcCall.of("USP_PAYMENT_GET_ALL").in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_status_id", Types.INTEGER, statusId).in("p_purpose_id", Types.INTEGER, purposeId)
				.in("p_bill_id", Types.INTEGER, billId).in("p_user_id", Types.INTEGER, userId)
				.in("p_from_date", Types.DATE, from == null ? null : java.sql.Date.valueOf(from))
				.in("p_to_date", Types.DATE, to == null ? null : java.sql.Date.valueOf(to)).totalRowsOut()
				.rows(PAYMENT));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	/** The amount is never passed: the procedure uses the amount locked on the application. */
	public ProcResult recordAdvance(int applicationId, int methodId, String gateway, String gatewayPaymentId,
			String referenceNo, String signature, String rawPayload, Integer actorId) {
		return executor.execute(ProcCall.of("USP_PAYMENT_RECORD_ADVANCE")
				.in("p_application_id", Types.INTEGER, applicationId).in("p_method_id", Types.INTEGER, methodId)
				.in("p_gateway", Types.VARCHAR, gateway).in("p_gateway_payment_id", Types.VARCHAR, gatewayPaymentId)
				.in("p_reference_no", Types.VARCHAR, referenceNo).in("p_gateway_signature", Types.VARCHAR, signature)
				.in("p_raw_payload", Types.VARCHAR, rawPayload).in("p_actor_id", Types.INTEGER, actorId)
				.insertOuts());
	}

	/**
	 * A tenant starts an online payment. The result carries OUT p_payment_id and p_order_amount.
	 * {@code amount} null means the whole amount that is due.
	 */
	public ProcResult createOrder(int billId, java.math.BigDecimal amount, String gateway, String orderId,
			Integer userId) {
		return executor.execute(ProcCall.of("USP_PAYMENT_CREATE_ORDER").in("p_bill_id", Types.INTEGER, billId)
				.in("p_amount", Types.DECIMAL, amount).in("p_gateway", Types.VARCHAR, gateway)
				.in("p_order_id", Types.VARCHAR, orderId).in("p_user_id", Types.INTEGER, userId).writeOuts()
				.out("p_payment_id", Types.INTEGER).out("p_order_amount", Types.DECIMAL));
	}

	/** The gateway reports the result. The result carries OUT p_bill_id. Safe to call twice. */
	public ProcResult confirm(int paymentId, boolean success, Integer methodId, String gatewayPaymentId,
			String signature, String rawPayload, Integer userId) {
		return executor.execute(ProcCall.of("USP_PAYMENT_CONFIRM").in("p_payment_id", Types.INTEGER, paymentId)
				.in("p_success", Types.TINYINT, Db.bit(success)).in("p_method_id", Types.INTEGER, methodId)
				.in("p_gateway_payment_id", Types.VARCHAR, gatewayPaymentId)
				.in("p_signature", Types.VARCHAR, signature).in("p_raw_payload", Types.VARCHAR, rawPayload)
				.in("p_user_id", Types.INTEGER, userId).writeOuts().out("p_bill_id", Types.INTEGER));
	}
}
