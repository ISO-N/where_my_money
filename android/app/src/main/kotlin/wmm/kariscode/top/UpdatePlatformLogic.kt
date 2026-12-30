package wmm.kariscode.top

import java.net.URI
import java.util.Locale

internal enum class DownloadOutcome {
    PENDING,
    RUNNING,
    PAUSED,
    SUCCESSFUL,
    FAILED,
}

internal enum class PauseCause { NETWORK, WIFI, OTHER }

internal enum class DownloadFailure {
    INSUFFICIENT_SPACE,
    CANNOT_RESUME,
    OTHER,
}

internal enum class TaskStatus(val wireValue: String) {
    QUEUED("queued"),
    RUNNING("running"),
    WAITING("waiting"),
    COMPLETE("complete"),
    VERIFYING("verifying"),
    READY("ready"),
    FAILED("failed"),
}

/** Coordinates persisted tasks across bridge instances sharing one process. */
internal class UpdateTaskLifecycle {
    companion object {
        private val lock = Any()
        private val verifications = mutableMapOf<Long, UpdateTaskLifecycle>()
    }

    private var closed = false
    val isActive: Boolean get() = synchronized(lock) { !closed }

    fun requireActive() {
        check(isActive) { "更新页面已关闭" }
    }

    fun <T> mutate(action: () -> T): T = synchronized(lock) {
        check(!closed) { "更新页面已关闭" }
        action()
    }

    fun close(): Boolean = synchronized(lock) {
        if (closed) false else { closed = true; true }
    }

    fun beginVerification(id: Long): Boolean = synchronized(lock) {
        if (closed || id in verifications) false else {
            verifications[id] = this
            true
        }
    }

    fun isVerifying(id: Long): Boolean = synchronized(lock) { id in verifications }

    fun finishVerification(id: Long) {
        synchronized(lock) {
            if (verifications[id] === this) verifications.remove(id)
        }
    }

    fun publishIfCurrent(
        expected: String,
        current: () -> String?,
        publish: () -> Unit,
    ): Boolean = synchronized(lock) {
        if (closed || current() != expected) false else { publish(); true }
    }
}

internal data class ResolvedTaskStatus(val status: TaskStatus, val reason: String? = null)

internal data class ReleaseRequest(
    val tag: String,
    val version: String,
    val build: Long,
    val abi: String,
    val assetId: Long,
    val url: String,
    val assetName: String,
    val size: Long,
    val digest: String?,
)

internal data class ResolvedTaskRequest(
    val id: Long,
    val tag: String,
    val status: TaskStatus,
    val received: Long,
    val total: Long,
    val reason: String?,
)

internal data class ResolvedTaskUpdate(
    val task: ResolvedTaskRequest,
    val shouldVerify: Boolean,
)

internal data class VerificationOutcome(
    val verified: Boolean,
    val failure: String?,
    val fileVersionCode: Long?,
)

internal fun releaseVersionCode(
    build: Long,
    abi: String,
    abiOffsets: Map<String, Long> = UpdateContract.abiOffsets,
): Long {
    if (build < UpdateContract.minBuild || build > UpdateContract.maxBuild) {
        throw IllegalArgumentException("安装包构建号无效")
    }
    val offset = abiOffsets[abi]
        ?: throw IllegalArgumentException("此设备架构暂不支持应用内更新")
    val code = build + offset
    if (code <= 0 || code > Int.MAX_VALUE.toLong()) {
        throw IllegalArgumentException("安装包构建号无效")
    }
    return code
}

internal fun validateReleaseRequest(
    request: ReleaseRequest,
    supportedAbis: List<String>,
    packageName: String = UpdateContract.packageName,
    expectedPackageName: String = UpdateContract.packageName,
    repository: String = UpdateContract.repository,
    abiOffsets: Map<String, Long> = UpdateContract.abiOffsets,
): ReleaseRequest {
    if (packageName != expectedPackageName) {
        throw IllegalArgumentException("安装包不属于当前应用，请重新检查更新")
    }
    val versionParts = request.version.split(".")
    if (versionParts.size != 3 ||
        versionParts.any { !Regex("(0|[1-9][0-9]*)").matches(it) } ||
        request.tag != UpdateContract.tagPattern
            .replace("{major}", versionParts[0])
            .replace("{minor}", versionParts[1])
            .replace("{patch}", versionParts[2])
            .replace("{build}", request.build.toString())
    ) {
        throw IllegalArgumentException("安装包来源或版本信息无效，请重新检查更新")
    }
    val preferredAbi = supportedAbis.firstOrNull()
        ?: throw IllegalArgumentException("此设备架构暂不支持应用内更新")
    if (request.abi != preferredAbi || !abiOffsets.containsKey(request.abi)) {
        throw IllegalArgumentException("此设备架构暂不支持应用内更新")
    }
    val expectedAssetName = UpdateContract.assetPattern.replace("{abi}", request.abi)
    if (request.assetName != expectedAssetName || request.assetId <= 0 || request.size <= 0) {
        throw IllegalArgumentException("安装包来源或版本信息无效，请重新检查更新")
    }
    val uri = try {
        URI(request.url)
    } catch (_: Exception) {
        throw IllegalArgumentException("安装包来源或版本信息无效，请重新检查更新")
    }
    val expectedPath = "/$repository/releases/download/${request.tag}/${request.assetName}"
    if (!uri.isAbsolute || uri.scheme != "https" || uri.host != "github.com" ||
        uri.rawUserInfo != null || uri.port != -1 || uri.rawQuery != null ||
        uri.rawFragment != null || uri.rawPath != expectedPath
    ) {
        throw IllegalArgumentException("安装包来源或版本信息无效，请重新检查更新")
    }
    val digest = request.digest?.takeUnless { it.isBlank() || it == "null" }
    if (digest != null && !Regex("sha256:[a-fA-F0-9]{64}").matches(digest)) {
        throw IllegalArgumentException("安装包校验信息无效")
    }
    releaseVersionCode(request.build, request.abi, abiOffsets)
    return request.copy(digest = digest)
}

internal fun resolveSystemDownload(
    outcome: DownloadOutcome,
    fileExists: Boolean,
    fileLength: Long,
    expectedSize: Long,
    verified: Boolean,
    failureReason: String? = null,
    pauseCause: PauseCause = PauseCause.OTHER,
    downloadFailure: DownloadFailure = DownloadFailure.OTHER,
): ResolvedTaskStatus {
    return when (outcome) {
        DownloadOutcome.PENDING -> ResolvedTaskStatus(TaskStatus.QUEUED)
        DownloadOutcome.RUNNING -> ResolvedTaskStatus(TaskStatus.RUNNING)
        DownloadOutcome.PAUSED -> ResolvedTaskStatus(
            TaskStatus.WAITING,
            when (pauseCause) {
                PauseCause.NETWORK -> "等待网络恢复后继续下载"
                PauseCause.WIFI -> "等待 Wi-Fi 后继续下载"
                PauseCause.OTHER -> "系统正在等待重试下载"
            },
        )
        DownloadOutcome.FAILED -> ResolvedTaskStatus(
            TaskStatus.FAILED,
            when (downloadFailure) {
                DownloadFailure.INSUFFICIENT_SPACE -> "存储空间不足，请清理后重新下载"
                DownloadFailure.CANNOT_RESUME -> "系统无法续传，请重新下载"
                DownloadFailure.OTHER -> "下载失败，请检查网络后重新下载"
            },
        )
        DownloadOutcome.SUCCESSFUL -> when {
            !fileExists -> ResolvedTaskStatus(TaskStatus.FAILED, "安装包已丢失，请重新下载")
            failureReason != null -> ResolvedTaskStatus(TaskStatus.FAILED, failureReason)
            verified && fileLength == expectedSize -> ResolvedTaskStatus(TaskStatus.READY)
            else -> ResolvedTaskStatus(TaskStatus.COMPLETE)
        }
    }
}

internal fun resolveTaskUpdate(
    id: Long,
    tag: String,
    received: Long,
    total: Long,
    system: ResolvedTaskStatus,
    verifying: Boolean,
): ResolvedTaskUpdate {
    val shouldVerify = system.status == TaskStatus.COMPLETE && !verifying
    val status = if (shouldVerify) TaskStatus.VERIFYING else system.status
    return ResolvedTaskUpdate(
        task = ResolvedTaskRequest(
            id = id,
            tag = tag,
            status = status,
            received = received,
            total = total,
            reason = if (status == TaskStatus.VERIFYING) null else system.reason,
        ),
        shouldVerify = shouldVerify,
    )
}

internal fun queryPauseCause(reason: Int): PauseCause = when (reason) {
    2 -> PauseCause.NETWORK
    3 -> PauseCause.WIFI
    else -> PauseCause.OTHER
}

internal fun queryDownloadFailure(reason: Int): DownloadFailure = when (reason) {
    1006 -> DownloadFailure.INSUFFICIENT_SPACE
    1008 -> DownloadFailure.CANNOT_RESUME
    else -> DownloadFailure.OTHER
}

internal fun resolveVerification(
    archivePackageName: String,
    expectedPackageName: String,
    archiveVersionName: String,
    expectedVersionName: String,
    archiveVersionCode: Long,
    expectedVersionCode: Long,
    installedVersionCode: Long,
    archiveSigners: Set<String>,
    installedSigners: Set<String>,
    abiEntryExists: Boolean,
    fileLength: Long,
    expectedSize: Long,
    digestMatches: Boolean,
): VerificationOutcome {
    val failure = when {
        fileLength != expectedSize -> "安装包不完整，请重新下载"
        !digestMatches -> "安装包校验失败，请重新下载"
        archivePackageName != expectedPackageName -> "安装包不属于当前应用，请重新下载"
        archiveVersionName != expectedVersionName || archiveVersionCode != expectedVersionCode ->
            "安装包与发布版本不一致，请查看 Release 页面"
        archiveVersionCode <= installedVersionCode -> "安装包版本不能用于升级当前应用"
        archiveSigners.isEmpty() || archiveSigners != installedSigners ->
            "安装包签名与当前应用不一致，请查看 Release 页面"
        !abiEntryExists -> "安装包架构与当前设备不一致"
        else -> null
    }
    return VerificationOutcome(
        verified = failure == null,
        failure = failure,
        fileVersionCode = archiveVersionCode,
    )
}

internal fun fileIdentity(assetId: Long, build: Long): String {
    if (assetId <= 0 || build < UpdateContract.minBuild || build > UpdateContract.maxBuild) {
        throw IllegalArgumentException("下载文件信息无效，请重新下载")
    }
    return "$assetId-$build.apk"
}

internal fun formatCertificateSha256(digest: ByteArray): String =
    digest.joinToString("") { "%02x".format(Locale.ROOT, it.toInt() and 0xff) }
