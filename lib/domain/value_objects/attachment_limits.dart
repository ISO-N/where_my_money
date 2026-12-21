const int maxAttachmentBytes = 15 * 1024 * 1024;
const int maxLiveAttachmentsPerTransaction = 10;
const String thumbnailRecipeVersion = 'v1';
const int defaultThumbnailWidth = 320;
const int maxThumbnailCacheBytes = 64 * 1024 * 1024;
const String purgedAttachmentReuseMessage =
    '该图片内容已在附件空间回收中清理，不能再次添加；请重新选择其他图片。';
