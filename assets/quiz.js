/* Quiz component — immediate-feedback multiple choice.
   Usage: drop a <div class="quiz" data-quiz> with options as buttons.
   Each button carries data-correct="true" on exactly one option.
   Same word count across options; vary which index is correct. */
(function () {
  document.querySelectorAll("[data-quiz]").forEach(function (quiz) {
    var opts = Array.prototype.slice.call(quiz.querySelectorAll(".opt"));
    var fb = quiz.querySelector(".fb");
    var answered = false;
    opts.forEach(function (btn) {
      btn.addEventListener("click", function () {
        if (answered) return;
        answered = true;
        var correct = btn.dataset.correct === "true";
        btn.classList.add(correct ? "correct" : "wrong");
        if (!correct) {
          opts.forEach(function (o) {
            if (o.dataset.correct === "true") o.classList.add("correct");
          });
        }
        opts.forEach(function (o) { o.disabled = true; });
        if (fb) {
          fb.textContent = correct
            ? (quiz.dataset.explain || "Correct.")
            : (quiz.dataset.explainWrong || "Not quite — the highlighted option is correct.");
          fb.className = "fb " + (correct ? "ok" : "no");
        }
      });
    });
  });
})();
