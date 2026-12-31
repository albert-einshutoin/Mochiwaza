// Standalone Vision measurement on the five pinned public minutes, one configuration per process.
#import <Foundation/Foundation.h>
#import <PDFKit/PDFKit.h>
#import <Vision/Vision.h>

static int recognize(NSString *path, int scale, const char *mode) {
    PDFDocument *pdf = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:path]];
    PDFPage *page = [pdf pageAtIndex:0];
    if (!page.string) return 2;
    NSRange label = [page.string rangeOfString:@"Meeting\\s*date" options:NSRegularExpressionSearch|NSCaseInsensitiveSearch];
    if (label.location == NSNotFound || NSMaxRange(label) > page.numberOfCharacters) return 3;
    CGRect box = [[page selectionForRange:label] boundsForPage:page];
    if (CGRectIsEmpty(box) || box.size.height >= 36) return 4;

    // Ground the crop on just the label. Do not supply the value or the underlying text to OCR.
    CGFloat width = CGRectGetMaxX([page boundsForBox:kPDFDisplayBoxMediaBox]) - CGRectGetMinX(box);
    if (width <= 0 || width > 1024) return 5;
    size_t w = (size_t)width * scale, h = (size_t)(box.size.height + 6) * scale;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, w, h, 8, 0, rgb, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    CGColorSpaceRelease(rgb);
    if (!ctx) return 6;
    CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
    CGContextFillRect(ctx, CGRectMake(0, 0, w, h));
    CGContextScaleCTM(ctx, scale, scale);
    CGContextTranslateCTM(ctx, 3 - box.origin.x, 3 - box.origin.y);
    [page drawWithBox:kPDFDisplayBoxMediaBox toContext:ctx];
    if (!strcmp(mode, "pixels")) {
        size_t stride = CGBitmapContextGetBytesPerRow(ctx);
        printf("%zu %zu %zu\n", w, h, stride);
        size_t count = fwrite(CGBitmapContextGetData(ctx), stride, h, stdout);
        CGContextRelease(ctx);
        return count == h ? 0 : 9;
    }
    BOOL fast = !strcmp(mode, "fast");
    CGImageRef image = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    if (!image) return 7;
    VNRecognizeTextRequest *request = [[VNRecognizeTextRequest alloc] init];
    request.recognitionLevel = fast ? VNRequestTextRecognitionLevelFast : VNRequestTextRecognitionLevelAccurate;
    request.recognitionLanguages = @[@"en-US"];
    request.usesLanguageCorrection = NO;
    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:image options:@{}];
    CGImageRelease(image);
    NSError *error = nil;
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    if (![handler performRequests:@[request] error:&error]) {
        fprintf(stderr, "vision %ld\n", (long)error.code);
        return 8;
    }
    NSArray *observations = [request.results sortedArrayUsingComparator:^NSComparisonResult(VNRecognizedTextObservation *a, VNRecognizedTextObservation *b) {
        return [@(a.boundingBox.origin.x) compare:@(b.boundingBox.origin.x)];
    }];
    NSMutableArray *tokens = [NSMutableArray array];
    for (VNRecognizedTextObservation *observation in observations) {
        NSString *word = [observation topCandidates:1].firstObject.string;
        if (word) [tokens addObject:word];
    }
    NSString *line = [tokens componentsJoinedByString:@" "];
    printf("%s\t%d\t%s\t%lu\t%.0f\t%s\n", path.lastPathComponent.UTF8String, scale,
           fast ? "fast" : "accurate", (unsigned long)request.revision,
           (NSProcessInfo.processInfo.systemUptime - start) * 1e9, line.UTF8String);
    return 0;
}

int main(int argc, const char **argv) {
    if (argc < 4 || (strcmp(argv[1], "1") && strcmp(argv[1], "2")) ||
        (strcmp(argv[2], "fast") && strcmp(argv[2], "accurate") && strcmp(argv[2], "pixels"))) return 1;
    for (int i = 3; i < argc; ++i) @autoreleasepool {
        int status = recognize(@(argv[i]), atoi(argv[1]), argv[2]);
        if (status) return status;
    }
    return 0;
}
