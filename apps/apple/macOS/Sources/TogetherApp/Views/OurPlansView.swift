import TogetherCore

@MainActor struct OurPlansView {
    let model: ApplicationModel
    var screen: TogetherWebView {
        model.plansMode == .tasks ? TaskListView(model: model).screen : WishesView(model: model).screen
    }
}
