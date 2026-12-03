package tech.csm.service;

import org.springframework.core.io.Resource;
import org.springframework.web.multipart.MultipartFile;

/** Saves uploaded images under app.upload.dir. The database keeps only the relative path returned here. */
public interface FileStorageService {

	/**
	 * Checks size and the real image type (read from the bytes, never from the name) without storing
	 * anything. Throws a validation error with a user-readable message.
	 *
	 * @return the detected MIME type
	 */
	String validate(MultipartFile file);

	/**
	 * Validates the file (see {@link #validate}) and stores it under a random name in
	 * {@code subDirectory}.
	 *
	 * @return the path relative to the upload directory, always with forward slashes
	 */
	String store(MultipartFile file, String subDirectory);

	/**
	 * Writes a file the server itself generated (e.g. an agreement PDF) at {@code relativePath} under the upload
	 * directory, replacing any file there. The path can never leave the upload directory.
	 *
	 * @return the path relative to the upload directory, always with forward slashes
	 */
	String storeBytes(byte[] content, String relativePath);

	/** Opens a stored file. The path can never leave the upload directory. */
	Resource load(String relativePath);

	/** MIME type for a stored file, decided by its extension. */
	String contentTypeOf(String relativePath);

	/** Removes a file, ignoring errors. Used to undo an upload whose database insert failed. */
	void deleteQuietly(String relativePath);
}
