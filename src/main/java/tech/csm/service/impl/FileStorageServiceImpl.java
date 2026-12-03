package tech.csm.service.impl;

import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import tech.csm.config.UploadProperties;
import tech.csm.exception.ProcedureException;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.service.FileStorageService;

@Service
public class FileStorageServiceImpl implements FileStorageService {

	private static final Logger log = LoggerFactory.getLogger(FileStorageServiceImpl.class);

	private final Path root;
	private final long maxBytes;
	private final Set<String> allowedTypes;

	public FileStorageServiceImpl(UploadProperties properties) {
		this.root = Paths.get(properties.dir()).toAbsolutePath().normalize();
		this.maxBytes = properties.maxFileSizeBytes();
		this.allowedTypes = Set.copyOf(properties.allowedTypes());
		try {
			Files.createDirectories(root);
		} catch (IOException ex) {
			throw new IllegalStateException("Cannot create the upload directory " + root, ex);
		}
	}

	@Override
	public String validate(MultipartFile file) {
		if (file == null || file.isEmpty()) {
			throw new ValidationException("The file is empty");
		}
		if (file.getSize() > maxBytes) {
			throw new ValidationException("The file is too large (max " + (maxBytes / (1024 * 1024)) + " MB)");
		}
		String mime = detectImageType(file);
		if (mime == null || !allowedTypes.contains(mime)) {
			throw new ValidationException("Only JPG, PNG and WebP images are allowed");
		}
		return mime;
	}

	@Override
	public String store(MultipartFile file, String subDirectory) {
		String mime = validate(file);

		String relative = subDirectory + "/" + UUID.randomUUID() + extensionFor(mime);
		Path target = root.resolve(relative).normalize();
		if (!target.startsWith(root)) {
			throw new ValidationException("Invalid upload location");
		}
		try {
			Files.createDirectories(target.getParent());
			try (InputStream in = file.getInputStream()) {
				Files.copy(in, target, StandardCopyOption.REPLACE_EXISTING);
			}
		} catch (IOException ex) {
			throw new ProcedureException("Could not save the uploaded file", ex);
		}
		return relative;
	}

	@Override
	public String storeBytes(byte[] content, String relativePath) {
		Path target = root.resolve(relativePath).normalize();
		if (!target.startsWith(root) || target.equals(root)) {
			throw new ValidationException("Invalid file location");
		}
		try {
			Files.createDirectories(target.getParent());
			// write beside the target and move it in, so a reader never sees a half-written file
			Path temp = Files.createTempFile(target.getParent(), "tmp-", ".part");
			Files.write(temp, content);
			Files.move(temp, target, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
		} catch (IOException ex) {
			throw new ProcedureException("Could not save the file", ex);
		}
		return root.relativize(target).toString().replace('\\', '/');
	}

	@Override
	public Resource load(String relativePath) {
		Path path = root.resolve(relativePath).normalize();
		if (!path.startsWith(root) || !Files.isRegularFile(path)) {
			throw new ResourceNotFoundException("File not found");
		}
		return new FileSystemResource(path);
	}

	@Override
	public String contentTypeOf(String relativePath) {
		String name = relativePath.toLowerCase(Locale.ROOT);
		if (name.endsWith(".pdf")) {
			return "application/pdf";
		}
		if (name.endsWith(".png")) {
			return "image/png";
		}
		if (name.endsWith(".webp")) {
			return "image/webp";
		}
		return "image/jpeg";
	}

	@Override
	public void deleteQuietly(String relativePath) {
		try {
			Path path = root.resolve(relativePath).normalize();
			if (path.startsWith(root)) {
				Files.deleteIfExists(path);
			}
		} catch (IOException ex) {
			log.warn("Could not delete {}: {}", relativePath, ex.getMessage());
		}
	}

	/** Reads the first bytes and recognises JPEG, PNG and WebP by their signatures. */
	private String detectImageType(MultipartFile file) {
		byte[] head = new byte[12];
		int read;
		try (InputStream in = file.getInputStream()) {
			read = in.readNBytes(head, 0, head.length);
		} catch (IOException ex) {
			throw new ValidationException("The file could not be read");
		}
		if (read >= 3 && (head[0] & 0xFF) == 0xFF && (head[1] & 0xFF) == 0xD8 && (head[2] & 0xFF) == 0xFF) {
			return "image/jpeg";
		}
		if (read >= 8 && (head[0] & 0xFF) == 0x89 && head[1] == 'P' && head[2] == 'N' && head[3] == 'G'
				&& head[4] == 0x0D && head[5] == 0x0A && head[6] == 0x1A && head[7] == 0x0A) {
			return "image/png";
		}
		if (read >= 12 && "RIFF".equals(new String(head, 0, 4, StandardCharsets.US_ASCII))
				&& "WEBP".equals(new String(head, 8, 4, StandardCharsets.US_ASCII))) {
			return "image/webp";
		}
		return null;
	}

	private static String extensionFor(String mime) {
		return switch (mime) {
		case "image/png" -> ".png";
		case "image/webp" -> ".webp";
		default -> ".jpg";
		};
	}
}
