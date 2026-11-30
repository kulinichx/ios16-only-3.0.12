//
//  DOModalTransitionScale.m
//  Dopamine
//
//  Created by tomt000 on 08/01/2024.
//

#import "DOModalTransitionScale.h"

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

    // A small starting scale keeps the spring overshoot subtle, as on the glass home.
    CGFloat scaleIn = self.forwards ? 0.90 : 0.92;
    CGFloat scaleOut = self.forwards ? 0.97 : 0.95;
    toView.alpha = 0.0;
    if (!reduceMotion) toView.transform = CGAffineTransformScale(toTransform, scaleIn, scaleIn);
    void (^animations)(void) = ^{
        toView.alpha = 1.0;
        fromView.alpha = 0.0;
        if (!reduceMotion) {
            toView.transform = toTransform;
            fromView.transform = CGAffineTransformScale(fromTransform, scaleOut, scaleOut);
        }
    };
    void (^completion)(BOOL) = ^(__unused BOOL finished) {
        BOOL cancelled = transitionContext.transitionWasCancelled;
        if (cancelled && addedToContainer) [toView removeFromSuperview];
        fromView.alpha = fromAlpha;
        fromView.transform = fromTransform;
        toView.alpha = cancelled ? toAlpha : 1.0;
        toView.transform = toTransform;
        [transitionContext completeTransition:!cancelled];
    };
    NSTimeInterval duration = [self transitionDuration:transitionContext];
    if (reduceMotion) {
        [UIView animateWithDuration:duration animations:animations completion:completion];
    } else {
        [UIView animateWithDuration:duration delay:0.0 usingSpringWithDamping:0.77 initialSpringVelocity:0.0
            options:UIViewAnimationOptionCurveEaseInOut animations:animations completion:completion];
    }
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
