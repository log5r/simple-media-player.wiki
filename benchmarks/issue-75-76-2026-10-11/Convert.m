#import <Foundation/Foundation.h>
#import <SFBAudioEngine/SFBAudioConverter.h>

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 3) return 2;
        NSError *error = nil;
        BOOL converted = [SFBAudioConverter convertFromURL:[NSURL fileURLWithPath:@(argv[1])]
                                                    toURL:[NSURL fileURLWithPath:@(argv[2])]
                                                    error:&error];
        if (!converted) NSLog(@"Conversion failed: %@", error);
        return converted ? 0 : 1;
    }
}
