package wmm.kariscode.top

import android.app.DownloadManager
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class AppUpdateLifecycleTest {
    private val releaseTag = "v1.0.0+2"
    private val packageName = "wmm.kariscode.top"

    private fun releaseRequest(
        abi: String = "arm64-v8a",
        version: String = "1.0.0",
        build: Long = 2,
        taskTag: String = releaseTag,
        url: String = "https://github.com/ISO-N/where_my_money/releases/download/$releaseTag/app-$abi-release.apk",
        assetName: String = "app-$abi-release.apk",
        assetId: Long = 42,
    ) = ReleaseRequest(
        tag = taskTag,
        version = version,
        build = build,
        abi = abi,
        assetId = assetId,
        url = url,
        assetName = assetName,
        size = 100,
        digest = "sha256:" + "a".repeat(64),
    )

    @Test
    fun releaseCodesAndAssetNamesMatchSharedContract() {
        assertEquals(1002L, releaseVersionCode(2, "armeabi-v7a"))
        assertEquals(2002L, releaseVersionCode(2, "arm64-v8a"))
        assertEquals(4002L, releaseVersionCode(2, "x86_64"))
        assertEquals("app-arm64-v8a-release.apk", UpdateContract.assetPattern.replace("{abi}", "arm64-v8a"))
        try {
            releaseVersionCode(0, "arm64-v8a")
            fail("零构建号必须拒绝")
        } catch (_: IllegalArgumentException) {
            // expected
        }
    }

    @Test
    fun downloadRequestValidatesSourceAndVersionBeforeInstalling() {
        val valid = releaseRequest()
        assertEquals(valid, validateReleaseRequest(valid, listOf("arm64-v8a"), packageName, packageName))
        for (invalid in listOf(
            releaseRequest(taskTag = "v1.0.0+3"),
            releaseRequest(url = "https://github.com/ISO-N/where_my_money/releases/download/v1.0.0+2/evil.apk"),
            releaseRequest(assetName = "app-arm64-v8a-release.apk.bak"),
            releaseRequest(assetId = 0),
            releaseRequest(abi = "armeabi-v7a"),
        )) {
            try {
                validateReleaseRequest(invalid, listOf("arm64-v8a"), packageName, packageName)
                fail("无效来源未被拒绝")
            } catch (_: IllegalArgumentException) {
                // expected
            }
        }
    }

    @Test
    fun successfulDownloadBecomesReadyOnlyAfterMetadataVerification() {
        val complete = resolveSystemDownload(
            outcome = DownloadOutcome.SUCCESSFUL,
            fileExists = true,
            fileLength = 100,
            expectedSize = 100,
            verified = false,
        )
        assertEquals(TaskStatus.COMPLETE, complete.status)
        val verifying = resolveTaskUpdate(42, releaseTag, 100, 100, complete, verifying = false)
        assertEquals(TaskStatus.VERIFYING, verifying.task.status)
        assertTrue(verifying.shouldVerify)
        val ready = resolveSystemDownload(
            outcome = DownloadOutcome.SUCCESSFUL,
            fileExists = true,
            fileLength = 100,
            expectedSize = 100,
            verified = true,
        )
        assertEquals(TaskStatus.READY, ready.status)
    }

    @Test
    fun interruptedAndMissingFilesExposeStableFailureReasons() {
        val paused = resolveSystemDownload(
            outcome = DownloadOutcome.PAUSED,
            fileExists = true,
            fileLength = 100,
            expectedSize = 100,
            verified = true,
            pauseCause = queryPauseCause(DownloadManager.PAUSED_WAITING_FOR_NETWORK),
        )
        assertEquals(TaskStatus.WAITING, paused.status)
        assertEquals("等待网络恢复后继续下载", paused.reason)
        val missing = resolveSystemDownload(
            outcome = DownloadOutcome.SUCCESSFUL,
            fileExists = false,
            fileLength = 0,
            expectedSize = 100,
            verified = true,
        )
        assertEquals(TaskStatus.FAILED, missing.status)
        assertEquals("安装包已丢失，请重新下载", missing.reason)
        val unknown = resolveSystemDownload(
            outcome = DownloadOutcome.FAILED,
            fileExists = false,
            fileLength = 0,
            expectedSize = 100,
            verified = true,
            downloadFailure = queryDownloadFailure(1006),
        )
        assertEquals(TaskStatus.FAILED, unknown.status)
        assertEquals("存储空间不足，请清理后重新下载", unknown.reason)
    }

    @Test
    fun everyVerificationFailureIsRejectedAndSuccessRequiresMatchingIdentity() {
        fun outcome(
            packageName: String = this.packageName,
            versionName: String = "1.0.0",
            versionCode: Long = 2002,
            signers: Set<String> = setOf("signer"),
            abi: Boolean = true,
            length: Long = 100,
            digest: Boolean = true,
        ) = resolveVerification(
            archivePackageName = packageName,
            expectedPackageName = this.packageName,
            archiveVersionName = versionName,
            expectedVersionName = "1.0.0",
            archiveVersionCode = versionCode,
            expectedVersionCode = 2002,
            installedVersionCode = 2001,
            archiveSigners = signers,
            installedSigners = setOf("signer"),
            abiEntryExists = abi,
            fileLength = length,
            expectedSize = 100,
            digestMatches = digest,
        )
        assertTrue(outcome().verified)
        assertFalse(outcome(packageName = "other").verified)
        assertFalse(outcome(versionName = "1.0.1").verified)
        assertFalse(outcome(versionCode = 3002).verified)
        assertFalse(outcome(signers = emptySet()).verified)
        assertFalse(outcome(signers = setOf("other")).verified)
        assertFalse(outcome(abi = false).verified)
        assertFalse(outcome(length = 99).verified)
        assertFalse(outcome(digest = false).verified)
        assertFalse(outcome(versionCode = 2001).verified)
    }

    @Test
    fun missingFilesAndRestartLeaveVerificationPendingOrFailedConsistently() {
        val complete = ResolvedTaskStatus(TaskStatus.COMPLETE)
        assertEquals(TaskStatus.COMPLETE, resolveTaskUpdate(7, releaseTag, 100, 100, complete, true).task.status)
        assertFalse(resolveTaskUpdate(7, releaseTag, 100, 100, complete, true).shouldVerify)
        assertEquals("7-2.apk", fileIdentity(7, 2))
        try {
            fileIdentity(0, 2)
            fail("无效任务 ID 必须拒绝")
        } catch (_: IllegalArgumentException) {
            // expected
        }
    }

    @Test
    fun certificateFingerprintFormatsUnsignedBytesWithoutSignExtension() {
        assertEquals(
            "80ff000a",
            formatCertificateSha256(byteArrayOf(0x80.toByte(), 0xff.toByte(), 0, 10)),
        )
    }

    @Test
    fun pauseReasonsMatchAndroidDownloadManagerConstants() {
        assertEquals(PauseCause.OTHER, queryPauseCause(DownloadManager.PAUSED_WAITING_TO_RETRY))
        assertEquals(PauseCause.NETWORK, queryPauseCause(DownloadManager.PAUSED_WAITING_FOR_NETWORK))
        assertEquals(PauseCause.WIFI, queryPauseCause(DownloadManager.PAUSED_QUEUED_FOR_WIFI))
    }

    @Test
    fun canceledAndReplacementTasksRejectLateVerificationPublication() {
        val lifecycle = UpdateTaskLifecycle()
        var task: String? = "original"
        assertTrue(lifecycle.publishIfCurrent("original", { task }) { task = "verified" })
        task = null
        assertFalse(lifecycle.publishIfCurrent("original", { task }) { task = "stale" })
        assertEquals(null, task)
        task = "replacement"
        assertFalse(lifecycle.publishIfCurrent("original", { task }) { task = "stale" })
        assertEquals("replacement", task)
        lifecycle.close()
    }

    @Test
    fun disposedBridgesCannotPublishOrDuplicateTheSameVerification() {
        val first = UpdateTaskLifecycle()
        val replacement = UpdateTaskLifecycle()
        val id = 991L
        try {
            assertTrue(first.beginVerification(id))
            assertFalse(replacement.beginVerification(id))
            assertTrue(first.close())
            assertFalse(first.close())
            assertFalse(first.isActive)
            var task: String? = "original"
            assertFalse(first.publishIfCurrent("original", { task }) { task = "stale" })
            assertEquals("original", task)
            assertFalse(first.beginVerification(992))
            assertFalse(replacement.beginVerification(id))
            first.finishVerification(id)
            assertTrue(replacement.beginVerification(id))
            assertTrue(replacement.publishIfCurrent("original", { task }) { task = "ready" })
            assertEquals("ready", task)
        } finally {
            first.finishVerification(id)
            replacement.finishVerification(id)
            replacement.close()
        }
    }
}
