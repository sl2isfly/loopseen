# Final-fix report (I-1, I-2, M-1, M-3, M-5, M-7, M-9)

- I-1: TodoExtractor model-add path. 야 is a predicate only if last token endsWith 야, matches MUST_AHEAD, or 야 is at index>=1 with <=2 chars after it (needed to keep "사야뎀" working; not in brief wording). Otherwise fit(words). fromOther is used only on the true-predicate branch (bare "해야뎀" still takes the other bubble, existing test modelTodoBareTakesOther); never when 야 is non-predicate. Test nonPredicateYaNeverUsesOtherBubble ("오늘 야근", "내일 야식" after "회의 자료 봤어?") failed first, passes now.
- I-2: ADD_DONE kept 0.60. TodoClassifierTest.doneTypoStaysBelowAddDone (사써, 보냇음). Spec note appended to results.
- M-1 inner try removed. M-3 VectorsFileTest in test_featurize.py. M-5 @Before reset in TodoExtractorTest/TodoPipelineTest. M-7 spec gate 2 wording. M-9 with-open in two tests.
- Gates: Kotlin collect.* all pass (0 failures). Persona rules-only 56/9 (>=50/<=9), with model 56/9 (>=56/<=9). Typo persona rules-only 43/11, rules+model 45/11 (c>a, d<=11). Python 27 tests OK, no ResourceWarning (-W error::ResourceWarning).
- Not touched: gen_data.py, todo_clf.bin, other minors. No adb.
