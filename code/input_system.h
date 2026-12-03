
extern char gAskQuestion;
extern char gInputBuffer[40];
extern unsigned char gInputBufferPos;
extern char gInputMaxSize;          // How many characters max are allowed
extern char gInputAcceptsEmpty;     // Do we accept nothing as a valid answer?
extern char gContainerRequestMode;  // Are we in container request mode? (arrow keys disabled, ESC aborts)

extern unsigned char gInputKey;
extern char gInputShift;
extern unsigned char gInputErrorCounter;
extern char gInputDone;

extern char gWordCount;          	        // How many tokens/word did we find in the input buffer
extern unsigned char gWordBuffer[MAX_WORDS];     	// One byte identifier of each of the identified words

typedef WORDS (*AnswerProcessingFun)();
extern AnswerProcessingFun gAnswerProcessingCallback;
extern const char* gInputMessage;

extern void AskInput();

extern void ResetInput();

