//
//  DOModalTransitionScale.m
//  Dopamine
//
//  Created by tomt000 on 08/01/2024.
//

#import "DOModalTransitionScale.h"
#import "DOMainViewController.h"

@interface DOModalTransitionScale ()

@property (nonatomic, assign) BOOL forwards;
@property (nonatomic, assign) BOOL glassSpring;

@end

@implementation DOModalTransitionScale

- (id)initForwards:(BOOL)forwards {
    return [self initForwards:forwards glassSpring:NO];
}

- (id)initForwards:(BOOL)forwards glassSpring:(BOOL)glassSpring {
    self = [super init];
    if (self) {
        _forwards = forwards;
        _glassSpring = glassSpring;
    }
    return self;
}

- (NSTimeInterval)transitionDuration:(nullable id<UIViewControllerContextTransitioning>)transitionContext {
    if (self.glassSpring) return UIAccessibilityIsReduceMotionEnabled() ? 0.20 : 0.90;
    return 0.5;
}

- (void)animateGlassSpring:(id<UIViewControllerContextTransitioning>)transitionContext {
    UIViewController *destination = [transitionContext viewControllerForKey:UITransitionContextToViewControllerKey];
    UIViewController *source = [transitionContext viewControllerForKey:UITransitionContextFromViewControllerKey];
    UIView *toView = [transitionContext viewForKey:UITransitionContextToViewKey] ?: destination.view;
    UIView *fromView = [transitionContext viewForKey:UITransitionContextFromViewKey] ?: source.view;
    UIView *container = transitionContext.containerView;
    if (!toView || !fromView) {
        [transitionContext completeTransition:NO];
        return;
    }
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    CGFloat fromAlpha = fromView.alpha;
    CGFloat toAlpha = toView.alpha;
    CGAffineTransform fromTransform = fromView.transform;
    CGAffineTransform toTransform = toView.transform;
    BOOL addedToContainer = toView.superview != container;
    [container addSubview:toView];
    CGRect finalFrame = [transitionContext finalFrameForViewController:destination];
    if (!CGRectIsEmpty(finalFrame)) toView.frame = finalFrame;
    // Lay out the incoming table and glass before applying the entry transform.
    [toView setNeedsLayout];
    [toView layoutIfNeeded];

    NSArray<UIView *> *panels = @[];
    NSArray<UIView *> *profileViews = @[];
    if (!reduceMotion && !self.forwards && [destination isKindOfClass:DOMainViewController.class]) {
        DOMainViewController *home = (DOMainViewController *)destination;
        panels = [home glassReturnPanels];
        profileViews = [home glassReturnProfileViews];
    }
    NSMutableArray<NSValue *> *panelTransforms = [NSMutableArray arrayWithCapacity:panels.count];
    NSMutableArray<NSValue *> *profileTransforms = [NSMutableArray arrayWithCapacity:profileViews.count];
    NSMutableArray<NSNumber *> *profileAlphas = [NSMutableArray arrayWithCapacity:profileViews.count];
    void (^restoreProfile)(void) = ^{
        [profileViews enumerateObjectsUsingBlock:^(UIView *view, NSUInteger index, BOOL *stop) {
            view.alpha = profileAlphas[index].doubleValue;
            view.transform = profileTransforms[index].CGAffineTransformValue;
        }];
    };
    [UIView performWithoutAnimation:^{
        toView.alpha = 0.0;
        if (!reduceMotion && self.forwards) {
            toView.transform = CGAffineTransformScale(toTransform, 0.90, 0.90);
        }
        for (UIView *panel in panels) {
            CGAffineTransform resting = panel.transform;
            [panelTransforms addObject:[NSValue valueWithCGAffineTransform:resting]];
            panel.transform = CGAffineTransformScale(CGAffineTransformTranslate(resting, 0.0, 8.0), 0.96, 0.96);
        }
        for (UIView *view in profileViews) {
            [profileAlphas addObject:@(view.alpha)];
            [profileTransforms addObject:[NSValue valueWithCGAffineTransform:view.transform]];
            view.alpha = 0.0;
            view.transform = CGAffineTransformTranslate(view.transform, 0.0, 4.0);
        }
    }];
    void (^crossfade)(void) = ^{
        toView.alpha = 1.0;
        fromView.alpha = 0.0;
    };
    void (^completion)(BOOL) = ^(__unused BOOL finished) {
        BOOL cancelled = transitionContext.transitionWasCancelled;
        [UIView performWithoutAnimation:^{
            if (cancelled && addedToContainer) [toView removeFromSuperview];
            fromView.alpha = fromAlpha;
            fromView.transform = fromTransform;
            toView.alpha = cancelled ? toAlpha : 1.0;
            toView.transform = toTransform;
            [panels enumerateObjectsUsingBlock:^(UIView *panel, NSUInteger index, BOOL *stop) {
                panel.transform = panelTransforms[index].CGAffineTransformValue;
            }];
            restoreProfile();
        }];
        [transitionContext completeTransition:!cancelled];
    };
    NSTimeInterval duration = [self transitionDuration:transitionContext];
    if (reduceMotion) {
        [UIView animateWithDuration:duration animations:crossfade completion:completion];
        return;
    }

    [UIView animateKeyframesWithDuration:duration delay:0.0 options:UIViewKeyframeAnimationOptionCalculationModeCubic animations:^{
        [UIView addKeyframeWithRelativeStartTime:0.0 relativeDuration:0.42 animations:crossfade];
        if (self.forwards) {
            // Explicitly cross the resting size before settling, rather than relying on spring overshoot.
            [UIView addKeyframeWithRelativeStartTime:0.0 relativeDuration:0.64 animations:^{
                toView.transform = CGAffineTransformScale(toTransform, 1.018, 1.018);
            }];
            [UIView addKeyframeWithRelativeStartTime:0.64 relativeDuration:0.36 animations:^{
                toView.transform = toTransform;
            }];
        } else {
            // The profile comes in together shortly after the title, with no scale or overshoot.
            [UIView addKeyframeWithRelativeStartTime:0.07 relativeDuration:0.38 animations:restoreProfile];
            // Keep the home root still; nearby panels reach their peaks at slightly different times.
            [panels enumerateObjectsUsingBlock:^(UIView *panel, NSUInteger index, BOOL *stop) {
                double start = index * MIN(0.055, 0.275 / MAX(1.0, (double)panels.count - 1.0));
                CGAffineTransform resting = panelTransforms[index].CGAffineTransformValue;
                [UIView addKeyframeWithRelativeStartTime:start relativeDuration:0.44 animations:^{
                    panel.transform = CGAffineTransformScale(CGAffineTransformTranslate(resting, 0.0, -1.5), 1.015, 1.015);
                }];
                [UIView addKeyframeWithRelativeStartTime:start + 0.44 relativeDuration:0.27 animations:^{
                    panel.transform = resting;
                }];
            }];
        }
    } completion:completion];
}


- (void)animateTransition:(id<UIViewControllerContextTransitioning>)transitionContext {
    if (self.glassSpring) {
        [self animateGlassSpring:transitionContext];
        return;
    }
    UIViewController *toViewController = [transitionContext viewControllerForKey:UITransitionContextToViewControllerKey];
    UIViewController *fromViewController = [transitionContext viewControllerForKey:UITransitionContextFromViewControllerKey];

    [[transitionContext containerView] addSubview:toViewController.view];

    float scaleIn = _forwards ? 0.7 : 0.9;
    float scaleOut = _forwards ? 0.9 : 0.7;

    toViewController.view.alpha = 0;
    toViewController.view.transform = CGAffineTransformScale(CGAffineTransformIdentity, scaleIn, scaleIn);

    [UIView animateWithDuration:0.2 animations:^{
        fromViewController.view.alpha = 0;
    }];
    
    [UIView animateWithDuration:0.6 delay:0.0 usingSpringWithDamping:0.9 initialSpringVelocity:2.0  options: UIViewAnimationOptionCurveEaseInOut animations:^{
        toViewController.view.alpha = 1;
        toViewController.view.transform = CGAffineTransformIdentity;
        fromViewController.view.transform = CGAffineTransformScale(CGAffineTransformIdentity, scaleOut, scaleOut);
    } completion:^(BOOL finished) {
        fromViewController.view.transform = CGAffineTransformIdentity;
        [transitionContext completeTransition:!transitionContext.transitionWasCancelled];
    }];
}

@end
