package tech.csm.constants;

/** Values of the OUT p_status_code returned by every write stored procedure. */
public final class ProcStatus {

	public static final int SUCCESS = 0;
	public static final int VALIDATION = 1;
	public static final int NOT_FOUND = 2;
	public static final int BUSINESS_RULE = 3;
	public static final int ERROR = 9;

	private ProcStatus() {
	}
}
